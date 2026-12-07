import Fastify, { type FastifyInstance, type FastifyServerOptions } from 'fastify';
import {
  serializerCompiler,
  validatorCompiler,
  type ZodTypeProvider
} from 'fastify-type-provider-zod';
import { zodToJsonSchema } from 'zod-to-json-schema';
import type { MgtdConfig } from 'meme-gtd-config';
import { ensureDatabase } from 'meme-gtd-db';
import { buildLogTargets } from 'meme-gtd-logger';
import type Database from 'better-sqlite3';
import { fileURLToPath } from 'node:url';
import { acceptsGzip, changedCommentIssue, createInitialCommentPage, gzipPage, initialCommentIssue } from './web/initialCommentPage.js';

export interface BuildAppOptions {
  config: MgtdConfig;
  corsAllowedOrigins?: string[];
  logger?:
    | FastifyServerOptions['logger']
    | {
        level?: string;
        prettyPrint?: boolean;
        logFile?: string;
      };
  requestTimeoutMs?: number;
  web?: { root: URL; initialCommentRenderer: URL };
}

/**
 * Build and configure the Fastify application instance
 * @param options Build options including config and logger settings
 * @returns Configured Fastify instance with ZodTypeProvider
 */
export async function buildApp(options: BuildAppOptions): Promise<FastifyInstance> {
  const { config, corsAllowedOrigins = ['*'], logger, requestTimeoutMs } = options;

  let fastifyLogger: FastifyServerOptions['logger'];
  if (logger && typeof (logger as any).info === 'function') {
    fastifyLogger = logger as FastifyServerOptions['logger'];
  } else {
    const loggerOptions =
      (logger as {
        level?: string;
        prettyPrint?: boolean;
        logFile?: string;
        stream?: NodeJS.WritableStream;
      }) ?? {};
    // An explicit stream (test log capture) takes precedence over transports
    const useTransport =
      !loggerOptions.stream && (loggerOptions.prettyPrint || loggerOptions.logFile);
    fastifyLogger = {
      level: loggerOptions.level ?? 'info',
      ...(loggerOptions.stream ? { stream: loggerOptions.stream } : {}),
      ...(useTransport && {
        transport: {
          targets: buildLogTargets({
            pretty: loggerOptions.prettyPrint,
            logFile: loggerOptions.logFile,
          }),
        },
      }),
    };
  }

  // Initialize Fastify with logger configuration
  const app = Fastify({
    logger: fastifyLogger,
    // Request body size limit: 10MB (sufficient for large memo/task bodies)
    bodyLimit: 10 * 1024 * 1024, // 10MB in bytes
    requestTimeout: requestTimeoutMs ?? 30_000,
  }).withTypeProvider<ZodTypeProvider>();

  // Register Zod validator and serializer compilers
  app.setValidatorCompiler(validatorCompiler);
  app.setSerializerCompiler(serializerCompiler);

  // Add request/response logging hooks
  app.addHook('onRequest', async (request) => {
    // Store request start time for response time calculation
    (request as any).startTime = Date.now();

    request.log.info(
      {
        requestId: request.id,
        method: request.method,
        url: request.url,
        userAgent: request.headers['user-agent'],
      },
      'Incoming request'
    );
  });

  app.addHook('onResponse', async (request, reply) => {
    const startTime = (request as any).startTime;
    const responseTime = startTime ? Date.now() - startTime : 0;

    request.log.info(
      {
        requestId: request.id,
        method: request.method,
        url: request.url,
        statusCode: reply.statusCode,
        responseTime: `${responseTime}ms`,
      },
      'Request completed'
    );
  });

  // Open database connection once and share across all requests
  const db = ensureDatabase(config);

  const webRoot = options.web?.root ?? new URL('../../web/dist/', import.meta.url);
  const renderer = options.web?.initialCommentRenderer ?? new URL('../../web/dist-server/initial-comment.mjs', import.meta.url);
  const initialCommentPage = createInitialCommentPage(db, new URL('index.html', webRoot), renderer);
  app.addHook('onResponse', async (request, reply) => {
    if (reply.statusCode >= 300) return;
    const issue = changedCommentIssue(request.method, request.url.split('?')[0]);
    if (issue) initialCommentPage.warm(issue);
  });

  // Store config and db in app context for handlers to access
  app.decorate('config', config);
  app.decorate('db', db);

  // Close database connection when server shuts down
  app.addHook('onClose', async () => {
    initialCommentPage.close();
    db.close();
  });

  // Register CORS middleware
  const { registerCors } = await import('./middleware/cors.js');
  await registerCors(app, { allowedOrigins: corsAllowedOrigins });

  // Register multipart plugin for file uploads
  await app.register(import('@fastify/multipart'), {
    limits: {
      fileSize: 10 * 1024 * 1024, // 10MB max file size
      files: 1, // 1 file at a time
    },
  });

  // Custom transform using zod-to-json-schema with OpenAPI 3 target
  const openApiTransform = ({ schema, url }: { schema: any; url: string }) => {
    if (!schema) {
      return { schema: undefined, url };
    }

    const transformed: any = { ...schema };
    const transformZodSchema = (value: any) =>
      zodToJsonSchema(value, {
        target: 'openApi3',
        $refStrategy: 'none',
      });

    const keysToTransform = ['body', 'querystring', 'params', 'headers'];

    for (const key of keysToTransform) {
      const value = schema[key];
      if (!value) continue;
      if (value && value._def) {
        try {
          transformed[key] = transformZodSchema(value);
        } catch (error) {
          console.error(`Error transforming schema for ${key} at ${url}:`, error);
          throw error;
        }
      }
    }

    if (schema.response && typeof schema.response === 'object') {
      const responses: Record<string, any> = {};

      for (const [statusCode, responseSchema] of Object.entries(schema.response as Record<string, any>)) {
        if (!responseSchema) continue;

        if (responseSchema._def) {
          try {
            responses[statusCode] = transformZodSchema(responseSchema);
          } catch (error) {
            console.error(`Error transforming response schema for status ${statusCode} at ${url}:`, error);
            throw error;
          }
        } else {
          responses[statusCode] = responseSchema;
        }
      }

      transformed.response = responses;
    }

    return {
      schema: transformed,
      url,
    };
  };

  // Register Swagger OpenAPI plugin
  await app.register(import('@fastify/swagger'), {
    openapi: {
      info: {
        title: 'meme-gtd API',
        description: 'HTTP REST API for meme-gtd. Web and iOS send X-MGTD-Actor: human on write requests. Other requests are attributed to AI by default.',
        version: '0.9.0',
      },
      servers: [
        {
          url: 'http://localhost:3000',
          description: 'Development server',
        },
      ],
      tags: [
        { name: 'System', description: 'Health and operational endpoints' },
        { name: 'Memos', description: 'Memo management endpoints' },
        { name: 'Tasks', description: 'Task management endpoints' },
        { name: 'Labels', description: 'Label management endpoints' },
        { name: 'Links', description: 'Link management endpoints' },
        { name: 'URL Links', description: 'External URL link management endpoints' },
        { name: 'Projects', description: 'Project management endpoints' },
        { name: 'Comments', description: 'Comment management endpoints' },
        { name: 'Attachments', description: 'Image attachment endpoints' },
        { name: 'ActivityLog', description: 'Activity log endpoints' },
        { name: 'Templates', description: 'Creation-time template endpoints' },
        { name: 'Sync', description: 'Offline sync endpoints (delta pull + outbox push)' },
      ],
    },
    transform: openApiTransform,
  });

  // Register Swagger UI
  await app.register(import('@fastify/swagger-ui'), {
    routePrefix: '/api-docs',
    uiConfig: {
      docExpansion: 'list',
      deepLinking: true,
    },
    staticCSP: true,
    transformStaticCSP: (header) => header,
  });

  // Register global error handler (must be imported after app is created)
  const { errorHandler } = await import('./middleware/errorHandler.js');
  app.setErrorHandler(errorHandler);

  // Register routes
  const { healthRoutes } = await import('./routes/health.js');
  await app.register(healthRoutes);

  const { memoRoutes } = await import('./routes/memos.js');
  await app.register(memoRoutes);

  const { taskRoutes } = await import('./routes/tasks.js');
  await app.register(taskRoutes);

  const { labelRoutes } = await import('./routes/labels.js');
  await app.register(labelRoutes);

  const { linkRoutes } = await import('./routes/links.js');
  await app.register(linkRoutes);

  const { urlLinkRoutes } = await import('./routes/urlLinks.js');
  await app.register(urlLinkRoutes);

  const { projectRoutes } = await import('./routes/projects.js');
  await app.register(projectRoutes);

  const { attachmentRoutes } = await import('./routes/attachments.js');
  await app.register(attachmentRoutes);

  const { activityLogRoutes } = await import('./routes/activity-log.js');
  await app.register(activityLogRoutes);

  const { syncRoutes } = await import('./routes/sync.js');
  await app.register(syncRoutes);

  // Register Article routes
  const { default: articlesRoutes } = await import('./routes/articles.js');
  await app.register(articlesRoutes, { prefix: '/api/articles' });

  const { default: templatesRoutes } = await import('./routes/templates.js');
  await app.register(templatesRoutes, { prefix: '/api/templates' });

  // Register Search routes
  const { default: searchRoutes } = await import('./routes/search.js');
  await app.register(searchRoutes, { prefix: '/api/search' });

  // Register static file serving for Web UI (after API routes)
  app.addHook('onSend', async (request, reply) => {
    if (request.url.startsWith('/assets/')) {
      const vary = reply.getHeader('vary');
      reply.header('vary', vary ? `${vary}, Accept-Encoding` : 'Accept-Encoding');
    }
  });
  await app.register(import('@fastify/static'), {
    preCompressed: true,
    root: fileURLToPath(webRoot),
    prefix: '/',
  });

  // クライアント側の画面遷移だけに HTML を返す。
  app.setNotFoundHandler(async (request, reply) => {
    const pathname = request.url.split('?')[0];
    if ((request.method === 'GET' || request.method === 'HEAD')
      && !pathname.startsWith('/api') && !pathname.startsWith('/assets/')
      && !/\.[^/]+$/.test(pathname)) {
      const issue = initialCommentIssue(pathname);
      if (issue) {
        reply.header('Cache-Control', 'private, no-store');
        if (request.method === 'GET') {
          try {
            const html = await initialCommentPage.render(pathname, issue);
            if (html) {
              const vary = reply.getHeader('vary');
              reply.header('Vary', vary ? `${vary}, Accept-Encoding` : 'Accept-Encoding');
              reply.type('text/html; charset=utf-8');
              if (acceptsGzip(request.headers['accept-encoding'])) {
                const compressed = await gzipPage(html);
                return reply.header('Content-Encoding', 'gzip').send(compressed);
              }
              return reply.send(html);
            }
          } catch (error) {
            request.log.debug({ err: error }, 'Initial comment rendering failed');
          }
        }
        return reply.sendFile('index.html', { cacheControl: false });
      }
      return reply.sendFile('index.html');
    } else {
      return reply.status(404).send({
        error: 'Not Found',
        code: 'NOT_FOUND',
        message: `Route ${request.method} ${request.url} not found`,
      });
    }
  });

  return app;
}

// Type augmentation for Fastify instance
declare module 'fastify' {
  interface FastifyInstance {
    config: MgtdConfig;
    db: Database.Database;
  }
}
