import type { ReactNode } from "react";
import type { StyleProp, ViewStyle } from "react-native";
import Animated, {
  useAnimatedStyle,
  useSharedValue,
  withSpring,
} from "react-native-reanimated";
import { PRESS_SCALE, PRESS_SPRING } from "@/src/shared/constants/motion";

interface PressHandlers {
  onPressIn: () => void;
  onPressOut: () => void;
}

interface Props {
  children: (handlers: PressHandlers) => ReactNode;
  style?: StyleProp<ViewStyle>;
}

// `style` only, never className: NativeWind does not reach a reanimated view
export function PressScale({ children, style }: Props) {
  const scale = useSharedValue(1);
  const animatedStyle = useAnimatedStyle(() => ({
    transform: [{ scale: scale.get() }],
  }));

  return (
    <Animated.View style={[style, animatedStyle]}>
      {children({
        onPressIn: () => scale.set(withSpring(PRESS_SCALE, PRESS_SPRING)),
        onPressOut: () => scale.set(withSpring(1, PRESS_SPRING)),
      })}
    </Animated.View>
  );
}
