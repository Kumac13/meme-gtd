import { z } from 'zod';

export const ActorSchema = z.enum(['human', 'ai']);
