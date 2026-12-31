import { useContext, type ReactNode } from "react";
import Animated, { useAnimatedStyle } from "react-native-reanimated";
import { PagerContext, type PagerScope } from "./PagerContext";

interface Props {
  children: ReactNode;
}

function StillOnPage({ scope, children }: Props & { scope: PagerScope }) {
  const { active, translateX } = scope;
  const style = useAnimatedStyle(() => ({
    opacity: active ? 1 : 0,
    transform: [{ translateX: -translateX.get() }],
  }));
  return <Animated.View style={style}>{children}</Animated.View>;
}

// a header each page draws itself: it stays put while only the body moves
export function PagerStill({ children }: Props) {
  const scope = useContext(PagerContext);
  if (!scope) return <>{children}</>;
  return <StillOnPage scope={scope}>{children}</StillOnPage>;
}
