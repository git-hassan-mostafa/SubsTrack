import type { ReactNode } from "react";
import { View } from "react-native";
import { Text } from "@/src/shared/components/Text";

interface LineProps {
  children: ReactNode;
  numberOfLines?: number;
  className?: string;
}

export type CardAmountTone = "default" | "muted" | "danger";

const TABULAR = { fontVariant: ["tabular-nums" as const] };

const AMOUNT_TONE_CLASSES: Record<CardAmountTone, string> = {
  default: "text-ink",
  muted: "text-gray-400 line-through",
  danger: "text-danger",
};

// the row's name; `className` carries LAYOUT only, never colour or size
export function CardTitle({
  children,
  numberOfLines,
  className = "",
}: LineProps) {
  return (
    <Text
      fontWeight="SemiBold"
      className={`text-[17px] leading-[26px] text-ink ${className}`}
      numberOfLines={numberOfLines}
    >
      {children}
    </Text>
  );
}

// the second line: what the row IS
export function CardSubtitle({
  children,
  numberOfLines,
  className = "",
}: LineProps) {
  return (
    <Text
      className={`text-sm text-gray-500 ${className}`}
      numberOfLines={numberOfLines}
    >
      {children}
    </Text>
  );
}

// the quietest line: when, who, or a figure's unit
export function CardMeta({
  children,
  numberOfLines,
  className = "",
}: LineProps) {
  return (
    <Text
      className={`text-xs text-gray-500 ${className}`}
      numberOfLines={numberOfLines}
    >
      {children}
    </Text>
  );
}

interface AmountProps extends LineProps {
  tone?: CardAmountTone;
}

// money on the row's trailing edge; `muted` = voided, `danger` = unpaid
export function CardAmount({
  children,
  tone = "default",
  numberOfLines,
  className = "",
}: AmountProps) {
  return (
    <Text
      fontWeight="SemiBold"
      className={`text-[17px] ${AMOUNT_TONE_CLASSES[tone]} ${className}`}
      style={TABULAR}
      numberOfLines={numberOfLines}
    >
      {children}
    </Text>
  );
}

interface CardChipsProps {
  children: ReactNode;
}

// the row's status words, side by side
export function CardChips({ children }: CardChipsProps) {
  return (
    <View className="flex-row flex-wrap items-center gap-x-3">
      {children}
    </View>
  );
}
