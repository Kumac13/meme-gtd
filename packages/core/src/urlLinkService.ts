import type { MgtdConfig } from 'meme-gtd-config';
import type { UrlLink, SourceType } from 'meme-gtd-shared';
import type Database from 'better-sqlite3';
import {
  ensureDatabase,
  createUrlLink as dbCreateUrlLink,
  listUrlLinks as dbListUrlLinks,
  deleteUrlLink as dbDeleteUrlLink,
  getUrlLinkById as dbGetUrlLinkById,
  updateUrlLink as dbUpdateUrlLink,
  type CreateUrlLinkInput,
  type UpdateUrlLinkInput
} from 'meme-gtd-db';

export interface UrlLinkServiceOptions {
  config?: MgtdConfig;
  db?: Database.Database;
  sourceType?: SourceType;
}

/** 同じ URL かを比べる形にする。GitHub の PR は番号より後ろと大文字小文字の違いを無視する。 */
const urlIdentity = (url: string): string => {
  const pullRequest = /^https?:\/\/(?:www\.)?github\.com\/[^/?#]+\/[^/?#]+\/pull\/\d+(?=$|[/?#])/i.exec(url);
  return pullRequest ? pullRequest[0].toLowerCase() : url;
};

export class UrlLinkService {
  private readonly db: Database.Database;

  constructor(private readonly options: UrlLinkServiceOptions) {
    if (options.db) {
      this.db = options.db;
    } else if (options.config) {
      this.db = ensureDatabase(options.config);
    } else {
      throw new Error('UrlLinkService requires either db or config option');
    }
  }

  /**
   * Create a new URL link for an issue
   * @param issueId Issue ID to attach the URL to
   * @param url URL string
   * @param title Optional display title
   * @returns Created URL link
   * @throws Error if issue not found
   */
  create(issueId: number, url: string, title?: string | null): UrlLink {
    return this.db.transaction(() => {
      // Validation: Check if issue exists
      const stmt = this.db.prepare('SELECT id FROM issues WHERE id = ? AND is_deleted = 0');
      const issueExists = stmt.get(issueId);
      if (!issueExists) {
        throw new Error(`Issue #${issueId} not found`);
      }

      // Create the URL link
      const input: CreateUrlLinkInput = {
        issueId,
        url,
        title: title ?? null
      };

      return dbCreateUrlLink(this.db, input);
    })();
  }

  /**
   * Create a URL link unless the issue already has the same URL
   * @returns The new or existing URL link, and whether it was created
   */
  createIfAbsent(issueId: number, url: string, title?: string | null): { urlLink: UrlLink; created: boolean } {
    return this.db.transaction(() => {
      const existing = this.list(issueId).find((link) => urlIdentity(link.url) === urlIdentity(url));
      return existing
        ? { urlLink: existing, created: false }
        : { urlLink: this.create(issueId, url, title), created: true };
    })();
  }

  /**
   * Get a URL link by ID
   * @param urlLinkId URL link ID
   * @returns URL link
   * @throws Error if URL link not found
   */
  getById(urlLinkId: number): UrlLink {
    return dbGetUrlLinkById(this.db, urlLinkId);
  }

  /**
   * List all URL links for a given issue
   * @param issueId Issue ID
   * @returns Array of URL links
   * @throws Error if issue not found
   */
  list(issueId: number): UrlLink[] {
    // Validation: Check if issue exists
    const stmt = this.db.prepare('SELECT id FROM issues WHERE id = ? AND is_deleted = 0');
    const issueExists = stmt.get(issueId);
    if (!issueExists) {
      throw new Error(`Issue #${issueId} not found`);
    }

    return dbListUrlLinks(this.db, issueId);
  }

  /**
   * Remove a URL link by ID
   * @param urlLinkId URL link ID to remove
   * @throws Error if URL link not found
   */
  remove(urlLinkId: number): void {
    dbDeleteUrlLink(this.db, urlLinkId);
  }

  /**
   * Update a URL link's title
   * @param urlLinkId URL link ID to update
   * @param title New title (or null to clear)
   * @returns Updated URL link
   * @throws Error if URL link not found
   */
  update(urlLinkId: number, title: string | null): UrlLink {
    const input: UpdateUrlLinkInput = { title };
    return dbUpdateUrlLink(this.db, urlLinkId, input);
  }
}
