import type { ComponentProps } from "react";
import { ActivityIndicator, View } from "react-native";
import { Ionicons } from "@expo/vector-icons";
import { PressableOpacity } from "@/src/shared/components/PressableOpacity";
import { COLORS } from "@/src/shared/constants";

interface Props {
  icon: ComponentProps<typeof Ionicons>["name"];
  onPress: () => void;
  accessibilityLabel?: string;
  color?: string;
  size?: number;
  badge?: boolean;
  loading?: boolean;
  disabled?: boolean;
  compact?: boolean;
}

const COMPACT_HIT_SLOP = { top: 4, bottom: 4 };

// `compact` = a page header's icon, narrower so four fit beside the title
export function IconButton({
  icon,
  onPress,
  accessibilityLabel,
  color = COLORS.gray700,
  size,
  badge = false,
  loading = false,
  disabled = false,
  compact = false,
}: Props) {
  return (
    <PressableOpacity
      onPress={onPress}
      disabled={disabled || loading}
      hitSlop={compact ? COMPACT_HIT_SLOP : undefined}
      ripple="borderless"
      accessibilityRole="button"
      accessibilityLabel={accessibilityLabel}
      className={`${compact ? "w-10 h-10" : "w-12 h-12"} items-center justify-center ${
        disabled ? "opacity-40" : ""
      }`}
    >
      {loading ? (
        <ActivityIndicator size="small" color={COLORS.gray600} />
      ) : (
        <Ionicons name={icon} size={size ?? (compact ? 22 : 24)} color={color} />
      )}
      {badge ? (
        <View className="absolute top-2 end-2 w-2 h-2 rounded-full bg-amber-500" />
      ) : null}
    </PressableOpacity>
  );
}
