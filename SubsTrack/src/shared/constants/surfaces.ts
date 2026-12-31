// flat white card with a hairline; never on a pressable's className — gotcha #46
export const CARD_SURFACE = "bg-white rounded-3xl border border-hairline";

export const CARD_SURFACE_DIMMED =
  "bg-white rounded-3xl border border-hairline opacity-60";

// room under the last row so the round + button never covers it
export const LIST_CONTENT = { paddingBottom: 96, flexGrow: 1 } as const;
