import { View } from "react-native";
import { Ionicons } from "@expo/vector-icons";
import { Text } from "@/src/shared/components/Text";
import type { Tone as SharedTone } from "@shared/shared/lib/tone";
import { COLORS } from "@/src/shared/constants";

export type StatTone = "default" | "danger" | "success" | "warning" | "primary";

type Tone = StatTone;

interface Props {
  label: string;
  value: string | number;
  sub?: string;
  tone?: Tone;
  icon?: keyof typeof Ionicons.glyphMap;
}

export const STAT_TONE: Record<SharedTone, StatTone> = {
  emerald: "success",
  teal: "success",
  red: "danger",
  orange: "warning",
  amber: "warning",
  indigo: "primary",
  violet: "primary",
  sky: "primary",
  gray: "default",
};

const TILE_BG: Record<Tone, string> = {
  default: "bg-gray-50",
  danger: "bg-red-50",
  success: "bg-success-light",
  warning: "bg-warning-light",
  primary: "bg-primary-container",
};

const ICON_COLOR: Record<Tone, string> = {
  default: COLORS.gray600,
  danger: COLORS.danger,
  success: COLORS.success,
  warning: COLORS.warning,
  primary: COLORS.primary,
};

const TABULAR = { fontVariant: ["tabular-nums" as const] };

// one figure on a softly coloured tile, for the dashboard and reports grids
export function StatTile({ label, value, sub, tone = "default", icon }: Props) {
  return (
    <View className={`flex-1 rounded-3xl p-4 ${TILE_BG[tone]}`}>
      <View className="flex-row items-center gap-2">
        <Text
          fontWeight="Bold"
          className="flex-1 text-2xl text-ink"
          style={TABULAR}
          numberOfLines={1}
          adjustsFontSizeToFit
          minimumFontScale={0.6}
        >
          {value}
        </Text>
        {icon ? (
          <View className="w-9 h-9 rounded-full bg-white items-center justify-center">
            <Ionicons name={icon} size={18} color={ICON_COLOR[tone]} />
          </View>
        ) : null}
      </View>
      <Text
        fontWeight="Medium"
        className="text-sm text-ink mt-1"
        numberOfLines={2}
      >
        {label}
      </Text>
      {sub ? <Text className="text-[13px] text-gray-600">{sub}</Text> : null}
    </View>
  );
}
