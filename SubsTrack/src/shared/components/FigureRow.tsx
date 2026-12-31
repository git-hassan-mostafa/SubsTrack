import type { ComponentProps } from "react";
import { View } from "react-native";
import type { Ionicons } from "@expo/vector-icons";
import { IconTile } from "@/src/shared/components/IconTile";
import { Text } from "@/src/shared/components/Text";
import { COLORS } from "@/src/shared/constants";

type FigureTone = "success" | "warning" | "danger";

const TONES: Record<FigureTone, { bg: string; icon: string }> = {
  success: { bg: "bg-success-light", icon: COLORS.success },
  warning: { bg: "bg-warning-light", icon: COLORS.warning },
  danger: { bg: "bg-red-50", icon: COLORS.danger },
};

const TABULAR = { fontVariant: ["tabular-nums" as const] };

interface Props {
  icon: ComponentProps<typeof Ionicons>["name"];
  tone: FigureTone;
  label: string;
  value: string;
  sub?: string;
}

// one money figure on one line: icon, name, then the number
export function FigureRow({ icon, tone, label, value, sub }: Props) {
  return (
    <View className="flex-row items-center gap-3 px-6 py-2.5">
      <IconTile
        icon={icon}
        color={TONES[tone].icon}
        bgClassName={TONES[tone].bg}
      />
      <View className="flex-1">
        <Text fontWeight="Medium" className="text-base leading-[26px] text-ink">
          {label}
        </Text>
        {sub ? <Text className="text-[13px] text-gray-500">{sub}</Text> : null}
      </View>
      <Text
        fontWeight="SemiBold"
        className={`text-[17px] max-w-[45%] ${
          tone === "danger" ? "text-danger" : "text-ink"
        }`}
        style={TABULAR}
        numberOfLines={1}
        adjustsFontSizeToFit
        minimumFontScale={0.7}
      >
        {value}
      </Text>
    </View>
  );
}
