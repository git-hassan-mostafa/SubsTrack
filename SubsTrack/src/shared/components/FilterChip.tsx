import type { ReactNode } from "react";
import { Ionicons } from "@expo/vector-icons";
import { Text } from "@/src/shared/components/Text";
import { PressableOpacity } from "@/src/shared/components/PressableOpacity";
import { COLORS } from "@/src/shared/constants";

interface Props {
  label: string;
  active: boolean;
  onPress: () => void;
  leading?: ReactNode;
  dropdown?: boolean;
  disabled?: boolean;
}

// logo blue when picked, plain grey otherwise
export function FilterChip({
  label,
  active,
  onPress,
  leading,
  dropdown = false,
  disabled = false,
}: Props) {
  return (
    <PressableOpacity
      onPress={onPress}
      disabled={disabled}
      accessibilityRole="button"
      accessibilityState={{ selected: active, disabled }}
      containerClassName={`rounded-full ${
        disabled
          ? "bg-gray-100 opacity-50"
          : active
            ? "bg-primary"
            : "bg-gray-100"
      }`}
      className="h-9 px-4 flex-row items-center gap-x-1.5"
    >
      {leading}
      <Text
        fontWeight="Medium"
        className={`text-sm ${active ? "text-white" : "text-gray-700"}`}
        numberOfLines={1}
      >
        {label}
      </Text>
      {dropdown ? (
        <Ionicons
          name="chevron-down"
          size={14}
          color={active ? COLORS.white : COLORS.gray500}
        />
      ) : null}
    </PressableOpacity>
  );
}
