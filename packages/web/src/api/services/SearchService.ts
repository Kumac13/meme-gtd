/* generated using openapi-typescript-codegen -- do not edit */
/* istanbul ignore file */
/* tslint:disable */
/* eslint-disable */
import type { CancelablePromise } from '../core/CancelablePromise';
import { OpenAPI } from '../core/OpenAPI';
import { request as __request } from '../core/request';
export class SearchService {
    /**
     * Keyword search
     * Search issues by keyword using partial text matching across title, body, and comments
     * @param q Search query text. A numeric query prioritizes the exact issue ID and includes text matches. #ID matches only the exact issue ID.
     * @param limit Maximum number of results to return
     * @param offset Pagination offset
     * @param types Comma-separated issue types to include (memo,task,article)
     * @param status Filter by issue status (e.g., open, done)
     * @param label Filter by label names (comma-separated, OR logic)
     * @param bookmarked Filter by bookmarked status (set to "true" to show only bookmarked)
     * @param order Sort order by updated_at
     * @param projectId Filter by project ID(s). Supports comma-separated values for OR logic (e.g., 1,2,3). Use "none" to filter issues not assigned to any project. Can be combined: "none,1".
     * @param scheduledFrom Only tasks whose scheduled date (or actual start date when unscheduled) is on or after this date (YYYY-MM-DD)
     * @param scheduledTo Only tasks whose scheduled date (or actual start date when unscheduled) is on or before this date (YYYY-MM-DD)
     * @param origin Only articles of this origin: saved from the web or created manually
     * @returns any Default Response
     * @throws ApiError
     */
    public static keywordSearch(
        q: string,
        limit: number = 20,
        offset?: number,
        types?: string,
        status?: string,
        label?: string,
        bookmarked?: string,
        order: 'asc' | 'desc' = 'desc',
        projectId?: string,
        scheduledFrom?: string,
        scheduledTo?: string,
        origin?: 'web' | 'manual',
    ): CancelablePromise<{
        /**
         * Search results grouped by issue
         */
        results: Array<{
            /**
             * Issue ID
             */
            id: number;
            /**
             * Issue type (memo, task, article)
             */
            type: string;
            /**
             * Issue title
             */
            title: string | null;
            /**
             * Issue body in Markdown
             */
            bodyMd: string;
            /**
             * Issue status
             */
            status: string | null;
            /**
             * Whether the issue is bookmarked
             */
            isBookmarked: boolean;
            /**
             * Labels assigned to the issue
             */
            labels: Array<string>;
            /**
             * Number of comments
             */
            commentCount: number;
            /**
             * Creation timestamp
             */
            createdAt: string;
            /**
             * Last update timestamp
             */
            updatedAt: string;
            /**
             * Match details
             */
            matches: Array<{
                /**
                 * Where the match was found
                 */
                field: 'issue' | 'comment';
                /**
                 * Comment ID if match is in a comment
                 */
                commentId: number | null;
                /**
                 * Matched text
                 */
                text: string;
            }>;
        }>;
        /**
         * Number of matching issues before pagination
         */
        total: number;
        /**
         * Page size
         */
        limit: number;
        /**
         * Current offset
         */
        offset: number;
    }> {
        return __request(OpenAPI, {
            method: 'GET',
            url: '/api/search/keyword',
            query: {
                'q': q,
                'limit': limit,
                'offset': offset,
                'types': types,
                'status': status,
                'label': label,
                'bookmarked': bookmarked,
                'order': order,
                'projectId': projectId,
                'scheduledFrom': scheduledFrom,
                'scheduledTo': scheduledTo,
                'origin': origin,
            },
            errors: {
                400: `Default Response`,
                500: `Default Response`,
            },
        });
    }
    /**
     * Export search results
     * Records a search.exported activity log entry and returns the items for the given IDs together with the filter context, for copying to clipboard
     * @param requestBody
     * @returns any Default Response
     * @throws ApiError
     */
    public static exportSearchResults(
        requestBody: {
            /**
             * Issue type being exported
             */
            type: 'memos' | 'tasks' | 'articles';
            /**
             * Filters currently applied to the list view
             */
            filters: {
                /**
                 * Free-text search query
                 */
                query?: string;
                /**
                 * Labels filter (OR)
                 */
                labels?: Array<string>;
                /**
                 * Start of date range filter
                 */
                dateFrom?: string;
                /**
                 * End of date range filter
                 */
                dateTo?: string;
                /**
                 * Whether bookmark-only filter is on
                 */
                bookmarked?: boolean;
                /**
                 * Project IDs filter
                 */
                projectIds?: Array<number>;
                /**
                 * Include items without project
                 */
                includeNoProject?: boolean;
                /**
                 * Task status filter
                 */
                status?: string;
            };
            /**
             * IDs of items to include (current page or loaded range). Ignored when scope="all".
             */
            itemIds: Array<number>;
            /**
             * Export scope. "loaded" (default) exports exactly the provided itemIds — the current page / loaded range. "all" ignores itemIds and exports every item matching filters, resolved server-side with no pagination.
             */
            scope?: 'loaded' | 'all';
            /**
             * Matched comment snippets keyed by item id (from keyword search)
             */
            matchedComments?: Record<string, string>;
            /**
             * Whether to include full comments for each item
             */
            includeComments?: boolean;
        },
    ): CancelablePromise<{
        type: 'memos' | 'tasks' | 'articles';
        total: number;
        /**
         * True when scope="all" matched more items than the export cap and the returned results were truncated to the cap.
         */
        truncated?: boolean;
        /**
         * Filters currently applied to the list view
         */
        filters: {
            /**
             * Free-text search query
             */
            query?: string;
            /**
             * Labels filter (OR)
             */
            labels?: Array<string>;
            /**
             * Start of date range filter
             */
            dateFrom?: string;
            /**
             * End of date range filter
             */
            dateTo?: string;
            /**
             * Whether bookmark-only filter is on
             */
            bookmarked?: boolean;
            /**
             * Project IDs filter
             */
            projectIds?: Array<number>;
            /**
             * Include items without project
             */
            includeNoProject?: boolean;
            /**
             * Task status filter
             */
            status?: string;
        };
        results: Array<({
            id: number;
            type: 'memo';
            bodyMd: string;
            labels: Array<string>;
            isBookmarked: boolean;
            createdAt: string;
            updatedAt: string;
            matchedComment?: string;
            comments?: Array<{
                id: number;
                bodyMd: string;
                createdAt: string;
                updatedAt: string;
            }>;
        } | {
            id: number;
            type: 'task';
            title: string | null;
            bodyMd: string;
            status: string | null;
            scheduledOn: string | null;
            labels: Array<string>;
            isBookmarked: boolean;
            createdAt: string;
            updatedAt: string;
            matchedComment?: string;
            comments?: Array<{
                id: number;
                bodyMd: string;
                createdAt: string;
                updatedAt: string;
            }>;
        } | {
            id: number;
            type: 'article';
            title: string | null;
            url: string | null;
            bodyMd: string;
            labels: Array<string>;
            isBookmarked: boolean;
            createdAt: string;
            updatedAt: string;
            matchedComment?: string;
            comments?: Array<{
                id: number;
                bodyMd: string;
                createdAt: string;
                updatedAt: string;
            }>;
        })>;
    }> {
        return __request(OpenAPI, {
            method: 'POST',
            url: '/api/search/export',
            body: requestBody,
            mediaType: 'application/json',
            errors: {
                400: `Default Response`,
                500: `Default Response`,
            },
        });
    }
}
