import { View } from "react-native";
import { Ionicons } from "@expo/vector-icons";
import type { Tone } from "@shared/shared/lib/tone";
import { initialsOf } from "@shared/core/utils/initials";
import { Text } from "@/src/shared/components/Text";
import { COLORS } from "@/src/shared/constants";

export type AvatarSize = 40 | 48 | 56 | 72;

const SIZE_CLASSES: Record<AvatarSize, { box: string; text: string }> = {
  40: { box: "w-10 h-10", text: "text-base" },
  48: { box: "w-12 h-12", text: "text-lg" },
  56: { box: "w-14 h-14", text: "text-xl" },
  72: { box: "w-[72px] h-[72px]", text: "text-2xl" },
};

const ICON_SIZE: Record<AvatarSize, number> = { 40: 20, 48: 24, 56: 28, 72: 34 };

const TONE_CLASSES: Record<Tone, { box: string; text: string }> = {
  emerald: { box: "bg-emerald-100", text: "text-emerald-700" },
  amber: { box: "bg-amber-100", text: "text-amber-700" },
  red: { box: "bg-red-100", text: "text-red-700" },
  orange: { box: "bg-orange-100", text: "text-orange-700" },
  sky: { box: "bg-sky-100", text: "text-sky-700" },
  gray: { box: "bg-gray-200", text: "text-gray-600" },
  indigo: { box: "bg-primary-container", text: "text-primary-on-container" },
  teal: { box: "bg-teal-100", text: "text-teal-700" },
  violet: { box: "bg-violet-100", text: "text-violet-700" },
};

interface Props {
  name: string;
  size?: AvatarSize;
  tone?: Tone;
}

// includeFontPadding off, or Cairo's tall line box pushes the letters low (#78)
export function Avatar({ name, size = 40, tone = "indigo" }: Props) {
  const initials = initialsOf(name);
  const classes = SIZE_CLASSES[size];

  return (
    <View
      className={`${classes.box} rounded-full ${TONE_CLASSES[tone].box} items-center justify-center`}
    >
      {initials ? (
        <Text
          fontWeight="SemiBold"
          className={`${classes.text} ${TONE_CLASSES[tone].text}`}
          style={{ includeFontPadding: false }}
          numberOfLines={1}
        >
          {initials}
        </Text>
      ) : (
        <Ionicons
          name="person"
          size={ICON_SIZE[size]}
          color={COLORS.onPrimaryContainer}
        />
      )}
    </View>
  );
}
