import { ActivityIndicator } from "react-native";
import { Text } from "@/src/shared/components/Text";
import { COLORS } from "../constants";
import { PressableOpacity } from "./PressableOpacity";
import { PressScale } from "./PressScale";

type Variant = "primary" | "danger" | "ghost";

interface ButtonProps {
  label: string;
  onPress: () => void;
  variant?: Variant;
  loading?: boolean;
  disabled?: boolean;
  fullWidth?: boolean;
}

const variantStyles: Record<
  Variant,
  { container: string; text: string; ripple: string }
> = {
  primary: { container: "bg-primary", text: "text-white", ripple: COLORS.rippleOnDark },
  danger: { container: "bg-danger", text: "text-white", ripple: COLORS.rippleOnDark },
  ghost: {
    container: "bg-white border border-gray-200",
    text: "text-ink",
    ripple: COLORS.ripple,
  },
};

const FULL_WIDTH = { width: "100%" } as const;

export function Button({
  label,
  onPress,
  variant = "primary",
  loading,
  disabled,
  fullWidth,
}: ButtonProps) {
  const styles = variantStyles[variant];
  const isDisabled = disabled || loading;

  return (
    <PressScale style={fullWidth ? FULL_WIDTH : undefined}>
      {(press) => (
        <PressableOpacity
          onPress={onPress}
          onPressIn={press.onPressIn}
          onPressOut={press.onPressOut}
          disabled={isDisabled}
          rippleColor={styles.ripple}
          accessibilityRole="button"
          containerClassName={`rounded-full ${styles.container} ${isDisabled ? "opacity-40" : ""}`}
          className="min-h-14 py-3 px-6 items-center justify-center"
        >
          {loading ? (
            <ActivityIndicator
              color={variant === "ghost" ? COLORS.gray700 : COLORS.white}
              size="small"
            />
          ) : (
            <Text fontWeight="SemiBold" className={`text-base ${styles.text}`}>
              {label}
            </Text>
          )}
        </PressableOpacity>
      )}
    </PressScale>
  );
}
