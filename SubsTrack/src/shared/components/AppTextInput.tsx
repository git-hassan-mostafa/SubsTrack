import { useRef, useState } from "react";
import {
  Platform,
  StyleSheet,
  TextInput,
  View,
  type TextInputProps,
  type TextStyle,
} from "react-native";
import { COLORS } from "@/src/shared/constants";
import { fontFamilyFor } from "@/src/shared/lib/fontFamily";
import { PressableOpacity } from "./PressableOpacity";

interface AppTextInputProps extends TextInputProps {
  containerClassName?: string;
}

const BASE_TEXT_STYLE: TextStyle = {
  includeFontPadding: false,
};

// the bordered multi-line note box every void / skip reason field uses
export const NOTE_FIELD_STYLE: TextStyle = {
  borderWidth: 1,
  borderColor: COLORS.gray200,
  borderRadius: 16,
  paddingHorizontal: 16,
  paddingVertical: 12,
  fontSize: 14,
  color: COLORS.ink,
  backgroundColor: COLORS.white,
  textAlignVertical: "top",
};

// the ONLY text field in the app — never `TextInput` (gotcha #78)
export function AppTextInput({
  containerClassName,
  onFocus,
  onBlur,
  style,
  ...props
}: AppTextInputProps) {
  const fieldRef = useRef<TextInput>(null);
  const [focused, setFocused] = useState(false);

  const shielded =
    Platform.OS !== "web" && !focused && props.editable !== false;

  return (
    <View className={containerClassName}>
      <TextInput
        {...props}
        ref={fieldRef}
        style={[BASE_TEXT_STYLE, { fontFamily: fontFamilyFor() }, style]}
        onFocus={(event) => {
          setFocused(true);
          onFocus?.(event);
        }}
        onBlur={(event) => {
          setFocused(false);
          onBlur?.(event);
        }}
      />
      {shielded ? (
        <PressableOpacity
          ripple="none"
          onPress={() => fieldRef.current?.focus()}
          style={StyleSheet.absoluteFill}
          accessibilityElementsHidden
          importantForAccessibility="no-hide-descendants"
        />
      ) : null}
    </View>
  );
}
