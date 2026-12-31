import {
  useContext,
  useLayoutEffect,
  useRef,
  useState,
  type ReactNode,
} from "react";
import { useWindowDimensions, View, type LayoutChangeEvent } from "react-native";
import { GestureDetector, usePanGesture } from "react-native-gesture-handler";
import Animated, {
  useAnimatedStyle,
  useSharedValue,
  withSpring,
  withTiming,
} from "react-native-reanimated";
import { scheduleOnRN } from "react-native-worklets";
import { FADE_MS, PAGE_SPRING } from "@/src/shared/constants/motion";
import { PagerContext } from "./PagerContext";
import { READING_DIRECTION, shouldTurn, swipeOffsets } from "./pagerMotion";

interface Props {
  stepKey: string | number;
  canPrev: boolean;
  canNext: boolean;
  onStep: (delta: number) => void;
  enabled?: boolean;
  children: ReactNode;
}

// one panel, no neighbours drawn: it leaves, steps, and the new one slides in
export function SwipeStepper({
  stepKey,
  canPrev,
  canNext,
  onStep,
  enabled = true,
  children,
}: Props) {
  const parent = useContext(PagerContext);
  const window = useWindowDimensions();
  const [width, setWidth] = useState(window.width);
  const offset = useSharedValue(0);
  const enterFrom = useRef(0);

  const step = (delta: number) => {
    enterFrom.current = READING_DIRECTION * delta * width;
    onStep(delta);
  };

  useLayoutEffect(() => {
    if (enterFrom.current === 0) return;
    offset.set(enterFrom.current);
    enterFrom.current = 0;
    offset.set(withSpring(0, PAGE_SPRING));
  }, [stepKey, offset]);

  const limits = swipeOffsets(canPrev, canNext);
  const pan = usePanGesture({
    activeOffsetX: limits.activeOffsetX,
    failOffsetX: limits.failOffsetX,
    failOffsetY: limits.failOffsetY,
    enabled,
    block: parent?.pans,
    onUpdate: (event) => {
      "worklet";
      offset.set(event.translationX);
    },
    onDeactivate: (event) => {
      "worklet";
      const leaving = event.translationX < 0 ? -1 : 1;
      const delta = -leaving * READING_DIRECTION;
      const allowed = delta > 0 ? canNext : canPrev;
      const turned =
        allowed &&
        !event.canceled &&
        shouldTurn(
          Math.abs(event.translationX) / width,
          (leaving * event.velocityX) / width,
        );
      if (!turned) {
        offset.set(withSpring(0, PAGE_SPRING));
        return;
      }
      offset.set(
        withTiming(leaving * width, { duration: FADE_MS }, (finished) => {
          "worklet";
          if (finished) scheduleOnRN(step, delta);
        }),
      );
    },
  });

  const style = useAnimatedStyle(() => ({
    transform: [{ translateX: offset.get() }],
  }));

  const measure = (event: LayoutChangeEvent) =>
    setWidth(event.nativeEvent.layout.width);

  return (
    <GestureDetector gesture={pan}>
      <View collapsable={false} onLayout={measure}>
        <Animated.View style={style}>{children}</Animated.View>
      </View>
    </GestureDetector>
  );
}
