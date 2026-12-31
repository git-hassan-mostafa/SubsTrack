import { createContext, useContext, useEffect } from "react";
import type { PanGesture } from "react-native-gesture-handler";
import type { SharedValue } from "react-native-reanimated";

export interface PagerScope {
  pans: PanGesture[];
  active: boolean;
  translateX: SharedValue<number>;
  lock: () => () => void;
}

// the page a component sits on; null outside any pager and inside a sheet
export const PagerContext = createContext<PagerScope | null>(null);

// keeps this page from being swiped away, e.g. while rows are being selected
export function useSwipeLock(locked: boolean) {
  const lock = useContext(PagerContext)?.lock;
  useEffect(() => {
    if (!locked || !lock) return;
    return lock();
  }, [locked, lock]);
}
