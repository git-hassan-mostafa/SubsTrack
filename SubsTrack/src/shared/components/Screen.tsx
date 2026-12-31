import type { ReactNode } from "react";
import { StyleSheet, View } from "react-native";
import {
  SafeAreaView,
  useSafeAreaInsets,
  type Edge,
} from "react-native-safe-area-context";

interface Props {
  children: ReactNode;
  edges?: Edge[];
}

const styles = StyleSheet.create({
  gradient: {
    position: "absolute",
    top: 0,
    left: 0,
    right: 0,
    height: 290,
    experimental_backgroundImage:
      "linear-gradient(to bottom, #dfe4ff 0%, #f3f1ff 45%, #ffffff 100%)",
  },
});

// the gradient runs under the status bar and the see-through PageHeader
export function Screen({
  children,
  edges = ["bottom", "left", "right"],
}: Props) {
  const { top } = useSafeAreaInsets();
  return (
    <View className="flex-1 bg-canvas">
      <View style={styles.gradient} />
      <View style={{ height: top }} />
      <SafeAreaView className="flex-1" edges={edges}>
        {children}
      </SafeAreaView>
    </View>
  );
}
