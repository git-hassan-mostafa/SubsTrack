import {
  useCallback,
  useContext,
  useEffect,
  useRef,
  useState,
  type ReactNode,
} from "react";
import {
  StyleSheet,
  useWindowDimensions,
  View,
  type LayoutChangeEvent,
} from "react-native";
import { GestureDetector, usePanGesture } from "react-native-gesture-handler";
import {
  useSharedValue,
  withSpring,
  type SharedValue,
} from "react-native-reanimated";
import { scheduleOnRN } from "react-native-worklets";
import { PAGE_SPRING } from "@/src/shared/constants/motion";
import { PagerContext } from "./PagerContext";
import { PagerPage, type Detour } from "./PagerPage";
import { READING_DIRECTION, shouldTurn, swipeOffsets } from "./pagerMotion";

const styles = StyleSheet.create({
  pager: { flex: 1, overflow: "hidden" },
});

interface Props {
  pages: string[];
  index: number;
  onIndexChange: (index: number) => void;
  renderPage: (key: string) => ReactNode;
  position?: SharedValue<number>;
  keepMounted?: boolean;
  enabled?: boolean;
}

function slideTo(
  position: SharedValue<number>,
  detour: SharedValue<Detour | null>,
  target: number,
  velocity: number,
  onSettled: (index: number) => void,
) {
  "worklet";
  position.set(
    withSpring(target, { ...PAGE_SPRING, velocity }, (finished) => {
      "worklet";
      if (!finished) return;
      detour.set(null);
      scheduleOnRN(onSettled, target);
    }),
  );
}

// pages follow the finger; a page mounts when a drag or a tap first needs it
export function SwipePager({
  pages,
  index,
  onIndexChange,
  renderPage,
  position: givenPosition,
  keepMounted = false,
  enabled = true,
}: Props) {
  const parent = useContext(PagerContext);
  const window = useWindowDimensions();
  const [width, setWidth] = useState(window.width);
  const [mounted, setMounted] = useState<string[]>([pages[index]]);
  const [locks, setLocks] = useState<Record<string, number>>({});

  const ownPosition = useSharedValue(index);
  const position = givenPosition ?? ownPosition;
  const detour = useSharedValue<Detour | null>(null);
  const home = useSharedValue(index);
  const side = useSharedValue(0);
  const grabbedAt = useSharedValue(index);
  const fingerAt = useSharedValue(0);
  const headingTo = useRef(index);

  const mountPage = (at: number) => {
    const key = pages[at];
    if (!key) return;
    setMounted((held) => (held.includes(key) ? held : [...held, key]));
  };

  if (keepMounted && !mounted.includes(pages[index])) mountPage(index);

  const settle = (at: number) => {
    if (headingTo.current !== at || !pages[at]) return;
    if (keepMounted) mountPage(at);
    else setMounted([pages[at]]);
  };

  const release = (at: number) => {
    headingTo.current = at;
    if (at !== index) onIndexChange(at);
  };

  const changeLock = useCallback((pageKey: string, change: number) => {
    setLocks((held) => ({ ...held, [pageKey]: (held[pageKey] ?? 0) + change }));
  }, []);

  useEffect(() => {
    const from = headingTo.current;
    if (from === index) return;
    headingTo.current = index;
    home.set(index);
    if (Math.abs(index - from) > 1) {
      const slot = index - Math.sign(index - from);
      detour.set({ page: from, slot });
      position.set(slot);
    }
    slideTo(position, detour, index, 0, settle);
  });

  const pageCount = pages.length;
  const limits = swipeOffsets(index > 0, index < pageCount - 1);
  const pan = usePanGesture({
    activeOffsetX: limits.activeOffsetX,
    failOffsetX: limits.failOffsetX,
    failOffsetY: limits.failOffsetY,
    enabled: enabled && pageCount > 1 && !locks[pages[index]],
    block: parent?.pans,
    onActivate: (event) => {
      "worklet";
      if (detour.get()) {
        detour.set(null);
        position.set(home.get());
      }
      side.set(0);
      grabbedAt.set(position.get());
      fingerAt.set(event.translationX);
    },
    onUpdate: (event) => {
      "worklet";
      const moved =
        (READING_DIRECTION * (event.translationX - fingerAt.get())) / width;
      if (side.get() === 0) {
        const towards = -Math.sign(moved);
        const wanted = home.get() + towards;
        if (towards === 0 || wanted < 0 || wanted >= pageCount) return;
        side.set(towards);
        scheduleOnRN(mountPage, wanted);
      }
      const neighbour = home.get() + side.get();
      const low = Math.min(home.get(), neighbour, grabbedAt.get());
      const high = Math.max(home.get(), neighbour, grabbedAt.get());
      position.set(Math.min(high, Math.max(low, grabbedAt.get() - moved)));
    },
    onDeactivate: (event) => {
      "worklet";
      const speed = (-READING_DIRECTION * event.velocityX) / width;
      const distance = (position.get() - home.get()) * side.get();
      const turned =
        !event.canceled && shouldTurn(distance, speed * side.get());
      const target = turned ? home.get() + side.get() : home.get();
      home.set(target);
      scheduleOnRN(release, target);
      slideTo(position, detour, target, speed, settle);
    },
  });

  const measure = (event: LayoutChangeEvent) =>
    setWidth(event.nativeEvent.layout.width);

  return (
    <GestureDetector gesture={pan}>
      <View style={styles.pager} collapsable={false} onLayout={measure}>
        {pages.map((key, slot) =>
          slot === index || mounted.includes(key) ? (
            <PagerPage
              key={key}
              pageKey={key}
              slot={slot}
              active={slot === index}
              width={width}
              position={position}
              detour={detour}
              pan={pan}
              onLock={changeLock}
            >
              {renderPage(key)}
            </PagerPage>
          ) : null,
        )}
      </View>
    </GestureDetector>
  );
}
