import { useContext } from "react";
import { ScrollView, type ScrollViewProps } from "react-native";
import { ScrollView as GestureScrollView } from "react-native-gesture-handler";
import { PagerContext } from "./PagerContext";

// a sideways row that wins over the pager around it; style it, never className
export function SwipeSafeScrollView(props: Omit<ScrollViewProps, "className">) {
  const scope = useContext(PagerContext);
  if (!scope) return <ScrollView horizontal {...props} />;
  return <GestureScrollView horizontal {...props} block={scope.pans} />;
}
