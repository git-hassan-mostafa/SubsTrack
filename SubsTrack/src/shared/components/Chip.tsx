import type { Tone } from "@shared/shared/lib/tone";
import { Text } from "@/src/shared/components/Text";

export type ChipTone = Tone;

export type ChipSize = "sm" | "md";

const TONE_CLASSES: Record<ChipTone, string> = {
  emerald: "text-success",
  amber: "text-amber-700",
  red: "text-danger",
  orange: "text-orange-700",
  sky: "text-sky-700",
  gray: "text-gray-500",
  indigo: "text-primary",
  teal: "text-teal-700",
  violet: "text-violet-700",
};

const SIZE_CLASSES: Record<ChipSize, string> = {
  sm: "text-sm",
  md: "text-base",
};

interface Props {
  text: string;
  tone: ChipTone;
  size?: ChipSize;
}

// a coloured word saying ONE fact, with no pill drawn around it
export function Chip({ text, tone, size = "sm" }: Props) {
  return (
    <Text
      fontWeight="Medium"
      className={`${SIZE_CLASSES[size]} ${TONE_CLASSES[tone]}`}
      numberOfLines={1}
    >
      {text}
    </Text>
  );
}
