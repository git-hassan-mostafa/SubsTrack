import { View } from "react-native";
import { Text } from "@/src/shared/components/Text";
import { PressableOpacity } from "./PressableOpacity";

export interface Segment<T extends string> {
  key: T;
  label: string;
}

interface SegmentedTabsProps<T extends string> {
  value: T;
  onChange: (value: T) => void;
  segments: Segment<T>[];
}

// page-level switcher (Transactions hub) and a per-row choice (sale line kind)
export function SegmentedTabs<T extends string>({
  value,
  onChange,
  segments,
}: SegmentedTabsProps<T>) {
  return (
    <View className="flex-row gap-6 border-b border-gray-200">
      {segments.map((seg) => {
        const active = seg.key === value;
        return (
          <PressableOpacity
            key={seg.key}
            onPress={() => onChange(seg.key)}
            ripple="none"
            accessibilityRole="tab"
            accessibilityState={{ selected: active }}
            className="min-h-12 justify-center"
          >
            <Text
              fontWeight={active ? "SemiBold" : "Medium"}
              className={`text-base ${active ? "text-primary" : "text-gray-500"}`}
              numberOfLines={1}
            >
              {seg.label}
            </Text>
            {active ? (
              <View className="absolute -bottom-px inset-x-0 h-0.5 bg-primary" />
            ) : null}
          </PressableOpacity>
        );
      })}
    </View>
  );
}
