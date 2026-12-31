import { View } from "react-native";
import { FilterChip } from "@/src/shared/components/FilterChip";
import { SwipeSafeScrollView } from "@/src/shared/components/pager/SwipeSafeScrollView";

const PILLS_ROW = { gap: 8, alignItems: "center" } as const;

export interface PillTab<T extends string> {
  key: T;
  label: string;
}

interface PillTabsProps<T extends string> {
  value: T;
  onChange: (value: T) => void;
  tabs: PillTab<T>[];
  className?: string;
}

// one line that scrolls sideways; persisted taps so a tap under a search box picks
export function PillTabs<T extends string>({
  value,
  onChange,
  tabs,
  className = "",
}: PillTabsProps<T>) {
  return (
    <View className={className}>
      <SwipeSafeScrollView
        showsHorizontalScrollIndicator={false}
        keyboardShouldPersistTaps="handled"
        contentContainerStyle={PILLS_ROW}
      >
        {tabs.map((tab) => (
          <FilterChip
            key={tab.key}
            label={tab.label}
            active={tab.key === value}
            onPress={() => onChange(tab.key)}
          />
        ))}
      </SwipeSafeScrollView>
    </View>
  );
}
