/** 一覧に続きがあるときの最後の行を返す。無ければ undefined。 */
export const formatNextPage = (shown: number, total: number, offset = 0): string | undefined =>
  shown > 0 && offset + shown < total
    ? `${shown} of ${total} shown. Next: --offset ${offset + shown}`
    : undefined;
