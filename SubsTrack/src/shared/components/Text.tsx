import { Text as RNText, TextProps, StyleSheet, Platform } from "react-native";
import { fontFamilyFor, type FontWeightName } from "@/src/shared/lib/fontFamily";

interface Props extends TextProps {
  fontWeight?: FontWeightName;
}

export function Text({ style, fontWeight, ...props }: Props) {
  const allStyles = [
    { fontFamily: fontFamilyFor(fontWeight, props.children) },
    Platform.OS === "web"
      ? {
          writingDirection: "ltr" as const,
        }
      : null,
    StyleSheet.flatten(style) ?? {},
  ];
  return <RNText style={allStyles} {...props} />;
}
