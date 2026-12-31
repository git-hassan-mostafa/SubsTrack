import type { ComponentProps } from "react";
import { Ionicons } from "@expo/vector-icons";
import { Text } from "@/src/shared/components/Text";
import { PressableOpacity } from "@/src/shared/components/PressableOpacity";
import { PressScale } from "@/src/shared/components/PressScale";
import { COLORS } from "@/src/shared/constants";

const SIZE = {
  48: { box: "w-12 h-12", icon: 21 },
  56: { box: "w-14 h-14", icon: 23 },
} as const;

interface Props {
  icon: ComponentProps<typeof Ionicons>["name"];
  label: string;
  onPress: () => void;
  disabled?: boolean;
  size?: keyof typeof SIZE;
  color?: string;
  bgClassName?: string;
}

const COLUMN = { flex: 1 } as const;

// round button with its label under it, white unless the caller colours it
export function RoundAction({
  icon,
  label,
  onPress,
  disabled = false,
  size = 48,
  color = COLORS.primary,
  bgClassName = "bg-white",
}: Props) {
  return (
    <PressScale style={COLUMN}>
      {(press) => (
        <PressableOpacity
          onPress={onPress}
          onPressIn={press.onPressIn}
          onPressOut={press.onPressOut}
          disabled={disabled}
          ripple="none"
          accessibilityRole="button"
          accessibilityLabel={label}
          className={`items-center px-1 ${disabled ? "opacity-40" : ""}`}
        >
          <PressableOpacity
            onPress={onPress}
            onPressIn={press.onPressIn}
            onPressOut={press.onPressOut}
            disabled={disabled}
            importantForAccessibility="no"
            containerClassName={`rounded-full mb-2 ${bgClassName}`}
            className={`${SIZE[size].box} items-center justify-center`}
          >
            <Ionicons name={icon} size={SIZE[size].icon} color={color} />
          </PressableOpacity>
          <Text
            fontWeight="Medium"
            numberOfLines={2}
            className="text-[13px] text-ink text-center"
          >
            {label}
          </Text>
        </PressableOpacity>
      )}
    </PressScale>
  );
}
