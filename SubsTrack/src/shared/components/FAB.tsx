import { StyleSheet } from "react-native";
import { Ionicons } from "@expo/vector-icons";
import { COLORS } from "@/src/shared/constants";
import { PressableOpacity } from "./PressableOpacity";
import { PressScale } from "./PressScale";

interface FABProps {
  onPress: () => void;
  icon?: keyof typeof Ionicons.glyphMap;
  accessibilityLabel?: string;
}

const styles = StyleSheet.create({
  place: {
    position: "absolute",
    bottom: 20,
    end: 20,
  },
});

export function FAB({ onPress, icon = "add", accessibilityLabel }: FABProps) {
  return (
    <PressScale style={styles.place}>
      {(press) => (
        <PressableOpacity
          onPress={onPress}
          onPressIn={press.onPressIn}
          onPressOut={press.onPressOut}
          accessibilityRole="button"
          accessibilityLabel={accessibilityLabel}
          rippleColor={COLORS.rippleOnDark}
          containerClassName="rounded-full bg-primary"
          className="h-[58px] w-[58px] items-center justify-center"
        >
          <Ionicons name={icon} size={28} color={COLORS.white} />
        </PressableOpacity>
      )}
    </PressScale>
  );
}
