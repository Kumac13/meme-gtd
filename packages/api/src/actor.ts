import type { FastifyRequest } from 'fastify';
import type { Actor } from 'meme-gtd-shared';

export const ACTOR_HEADER = 'x-mgtd-actor';

export function requestActor(request: FastifyRequest): Actor {
  return request.headers[ACTOR_HEADER] === 'human' ? 'human' : 'ai';
}
