import { useState } from "react";
import {
  I18nManager,
  StyleSheet,
  View,
  type LayoutRectangle,
} from "react-native";
import Animated, {
  interpolate,
  useAnimatedStyle,
  useDerivedValue,
  withSpring,
  type SharedValue,
} from "react-native-reanimated";
import { Text } from "@/src/shared/components/Text";
import { COLORS } from "@/src/shared/constants";
import { PAGE_SPRING } from "@/src/shared/constants/motion";
import { PressableOpacity } from "./PressableOpacity";

export interface Segment<T extends string> {
  key: T;
  label: string;
}

interface SegmentedTabsProps<T extends string> {
  value: T;
  onChange: (value: T) => void;
  segments: Segment<T>[];
  position?: SharedValue<number>;
}

interface UnderlineProps {
  index: number;
  frames: LayoutRectangle[];
  trackWidth: number;
  position?: SharedValue<number>;
}

const styles = StyleSheet.create({
  underline: {
    position: "absolute",
    bottom: -1,
    start: 0,
    height: 2,
    borderRadius: 2,
    backgroundColor: COLORS.primary,
  },
});

// `x` is measured from the left even in Arabic, where `start` is the right
function shiftOf(frame: LayoutRectangle, trackWidth: number): number {
  return I18nManager.isRTL ? frame.x + frame.width - trackWidth : frame.x;
}

// with a pager's position it follows the finger, else it slides on a tap
function Underline({ index, frames, trackWidth, position }: UnderlineProps) {
  const slots = frames.map((_, slot) => slot);
  const shifts = frames.map((frame) => shiftOf(frame, trackWidth));
  const widths = frames.map((frame) => frame.width);
  const at = useDerivedValue(() =>
    position ? position.get() : withSpring(index, PAGE_SPRING),
  );
  const style = useAnimatedStyle(() => ({
    width: interpolate(at.get(), slots, widths, "clamp"),
    transform: [{ translateX: interpolate(at.get(), slots, shifts, "clamp") }],
  }));
  return <Animated.View style={[styles.underline, style]} />;
}

// page-level switcher (Transactions hub) and a per-row choice (sale line kind)
export function SegmentedTabs<T extends string>({
  value,
  onChange,
  segments,
  position,
}: SegmentedTabsProps<T>) {
  const [trackWidth, setTrackWidth] = useState(0);
  const [measured, setMeasured] = useState<Record<string, LayoutRectangle>>({});
  const frames = segments.flatMap((seg) => measured[seg.key] ?? []);
  const ready =
    trackWidth > 0 && segments.length > 1 && frames.length === segments.length;

  return (
    <View
      className="flex-row gap-6 border-b border-gray-200"
      onLayout={(event) => setTrackWidth(event.nativeEvent.layout.width)}
    >
      {segments.map((seg) => {
        const active = seg.key === value;
        return (
          <View
            key={seg.key}
            onLayout={(event) => {
              const frame = event.nativeEvent.layout;
              setMeasured((held) => ({ ...held, [seg.key]: frame }));
            }}
          >
            <PressableOpacity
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
            </PressableOpacity>
          </View>
        );
      })}
      {ready ? (
        <Underline
          index={segments.findIndex((seg) => seg.key === value)}
          frames={frames}
          trackWidth={trackWidth}
          position={position}
        />
      ) : null}
    </View>
  );
}
