import { I18nManager } from "react-native";

// Android does not flip the slide by itself in Arabic
export const STACK_OPTIONS = {
  headerShown: false,
  animation: I18nManager.isRTL ? "slide_from_left" : "slide_from_right",
} as const;
