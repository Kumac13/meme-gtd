import type { FastifyInstance } from 'fastify';
import type { ZodTypeProvider } from 'fastify-type-provider-zod';
import { z } from 'zod';
import {
  createLinkHandler,
  updateLinkHandler,
  getLinksGraphHandler,
  listLinksHandler,
  deleteLinkHandler,
} from '../handlers/linkHandlers.js';
import {
  CreateLinkRequestSchema,
  UpdateLinkRequestSchema,
  LinkSchema,
  LinkWithDirectionSchema,
  LinkIdParamsSchema,
  IssueIdForLinksParamsSchema,
  ListLinksQuerySchema,
  LinksGraphQuerySchema,
  LinksGraphSchema,
} from '../schemas/linkSchemas.js';
import { ErrorResponseSchema } from '../schemas/errorSchemas.js';

/**
 * Register link routes
 * @param app Fastify instance
 */
export async function linkRoutes(app: FastifyInstance) {
  const server = app.withTypeProvider<ZodTypeProvider>();

  server.get(
    '/api/links/graph',
    {
      schema: {
        tags: ['Links'],
        summary: 'Get the issue link graph',
        description: 'Read the active issue graph in one snapshot. Reachability is computed before filters, and the root is always included.',
        operationId: 'getLinksGraph',
        querystring: LinksGraphQuerySchema,
        response: {
          200: LinksGraphSchema,
          400: ErrorResponseSchema,
          404: ErrorResponseSchema,
          500: ErrorResponseSchema,
        },
      },
    },
    getLinksGraphHandler
  );

  // POST /api/links - Create a new link
  server.post(
    '/api/links',
    {
      schema: {
        tags: ['Links'],
        summary: 'Create link',
        description: 'Create a link between two issues',
        operationId: 'createLink',
        body: CreateLinkRequestSchema,
        response: {
          201: LinkSchema,
          400: ErrorResponseSchema,
          404: ErrorResponseSchema,
          500: ErrorResponseSchema,
        },
      },
    },
    createLinkHandler
  );

  // GET /api/issues/:id/links - List all links for an issue
  server.get(
    '/api/issues/:id/links',
    {
      schema: {
        tags: ['Links'],
        summary: 'List issue links',
        description: 'List all links for a given issue with direction. Optionally filter by link type using ?type= query parameter.',
        operationId: 'listIssueLinks',
        params: IssueIdForLinksParamsSchema,
        querystring: ListLinksQuerySchema,
        response: {
          200: z.array(LinkWithDirectionSchema),
          400: ErrorResponseSchema,
          404: ErrorResponseSchema,
          500: ErrorResponseSchema,
        },
      },
    },
    listLinksHandler
  );

  server.patch(
    '/api/links/:id',
    {
      schema: {
        tags: ['Links'],
        summary: 'Change link type',
        description: 'Update the relationship and its direction between the same two issues. Preserves the link ID and creation time.',
        operationId: 'updateLink',
        params: LinkIdParamsSchema,
        body: UpdateLinkRequestSchema,
        response: {
          200: LinkSchema,
          400: ErrorResponseSchema,
          404: ErrorResponseSchema,
          500: ErrorResponseSchema,
        },
      },
    },
    updateLinkHandler
  );

  // DELETE /api/links/:id - Delete a link
  server.delete(
    '/api/links/:id',
    {
      schema: {
        tags: ['Links'],
        summary: 'Delete link',
        description: 'Delete a link by ID',
        operationId: 'deleteLink',
        params: LinkIdParamsSchema,
        response: {
          204: z.void(),
          404: ErrorResponseSchema,
          500: ErrorResponseSchema,
        },
      },
    },
    deleteLinkHandler
  );
}
