import { useCallback, useContext, type ReactNode } from "react";
import { StyleSheet } from "react-native";
import type { PanGesture } from "react-native-gesture-handler";
import Animated, {
  useAnimatedStyle,
  useDerivedValue,
  type SharedValue,
} from "react-native-reanimated";
import { PagerContext } from "./PagerContext";
import { READING_DIRECTION } from "./pagerMotion";

const OUT_OF_SIGHT = 1000;

// a jump over several pages draws `page` at `slot`, right beside the target
export interface Detour {
  page: number;
  slot: number;
}

interface Props {
  pageKey: string;
  slot: number;
  active: boolean;
  width: number;
  position: SharedValue<number>;
  detour: SharedValue<Detour | null>;
  pan: PanGesture;
  onLock: (pageKey: string, change: number) => void;
  children: ReactNode;
}

function slotNow(slot: number, detour: Detour | null): number {
  "worklet";
  if (!detour) return slot;
  if (detour.page === slot) return detour.slot;
  return detour.slot === slot ? OUT_OF_SIGHT : slot;
}

export function PagerPage({
  pageKey,
  slot,
  active,
  width,
  position,
  detour,
  pan,
  onLock,
  children,
}: Props) {
  const parent = useContext(PagerContext);
  const parentLock = parent?.lock;

  const translateX = useDerivedValue(
    () =>
      READING_DIRECTION *
      (slotNow(slot, detour.get()) - position.get()) *
      width,
  );
  const style = useAnimatedStyle(() => ({
    transform: [{ translateX: translateX.get() }],
  }));

  const lock = useCallback(() => {
    const releaseParent = parentLock?.();
    onLock(pageKey, 1);
    return () => {
      onLock(pageKey, -1);
      releaseParent?.();
    };
  }, [pageKey, onLock, parentLock]);

  return (
    <PagerContext.Provider
      value={{ pans: [pan, ...(parent?.pans ?? [])], active, translateX, lock }}
    >
      <Animated.View
        style={[StyleSheet.absoluteFill, style]}
        pointerEvents={active ? "auto" : "none"}
        accessibilityElementsHidden={!active}
        importantForAccessibility={active ? "auto" : "no-hide-descendants"}
      >
        {children}
      </Animated.View>
    </PagerContext.Provider>
  );
}
