import { type ComponentProps, type ReactNode } from "react";
import { View } from "react-native";
import { Ionicons } from "@expo/vector-icons";
import type { Tone } from "@shared/shared/lib/tone";
import { PressableOpacity } from "@/src/shared/components/PressableOpacity";
import { Checkbox } from "@/src/shared/components/Checkbox";
import { Avatar } from "@/src/shared/components/Avatar";
import { IconButton } from "@/src/shared/components/IconButton";
import { IconTile } from "@/src/shared/components/IconTile";
import { COLORS } from "@/src/shared/constants";

interface EntityCardProps {
  icon?: ComponentProps<typeof Ionicons>["name"];
  iconColor?: string;
  iconBgClassName?: string;
  renderIcon?: ReactNode;
  avatarName?: string;
  avatarTone?: Tone;

  onPress?: () => void;
  onMenu?: () => void;
  menuLoading?: boolean;
  reserveMenuSpace?: boolean;

  selectionMode?: boolean;
  selected?: boolean;
  onToggleSelect?: () => void;
  onEnterSelection?: () => void;

  dimmed?: boolean;
  disabled?: boolean;
  className?: string;

  children: ReactNode;
}

function Leading({
  icon,
  iconColor,
  iconBgClassName,
  renderIcon,
  avatarName,
  avatarTone,
}: Pick<
  EntityCardProps,
  | "icon"
  | "iconColor"
  | "iconBgClassName"
  | "renderIcon"
  | "avatarName"
  | "avatarTone"
>) {
  if (renderIcon) {
    return (
      <View className="w-10 h-10 items-center justify-center">{renderIcon}</View>
    );
  }
  if (avatarName !== undefined) {
    return <Avatar name={avatarName} tone={avatarTone} />;
  }
  if (icon) {
    return <IconTile icon={icon} color={iconColor} bgClassName={iconBgClassName} />;
  }
  return null;
}

// flat list row; icon or avatar is optional, plain text rows are the default
export function EntityCard({
  icon,
  iconColor = COLORS.primary,
  iconBgClassName = "bg-primary-container",
  renderIcon,
  avatarName,
  avatarTone,
  onPress,
  onMenu,
  menuLoading = false,
  reserveMenuSpace = false,
  selectionMode = false,
  selected = false,
  onToggleSelect,
  onEnterSelection,
  dimmed = false,
  disabled = false,
  className = "",
  children,
}: EntityCardProps) {
  const hasLeading =
    selectionMode || !!renderIcon || !!icon || avatarName !== undefined;

  return (
    <PressableOpacity
      onPress={() => (selectionMode ? onToggleSelect?.() : onPress?.())}
      onLongPress={selectionMode ? undefined : (onEnterSelection ?? onMenu)}
      disabled={disabled}
      containerClassName={`${selected ? "bg-primary-container/50" : ""} ${
        dimmed ? "opacity-60" : ""
      } ${className}`}
      className="ps-6 pe-2 py-3 min-h-[74px] flex-row items-center"
    >
      <View
        className={`absolute bottom-0 end-0 h-px bg-hairline ${
          hasLeading ? "start-[76px]" : "start-6"
        }`}
      />
      <View className={hasLeading ? "me-3 flex-shrink-0" : ""}>
        {selectionMode ? (
          <View className="w-10 h-10 items-center justify-center">
            <Checkbox checked={selected} />
          </View>
        ) : (
          <Leading
            icon={icon}
            iconColor={iconColor}
            iconBgClassName={iconBgClassName}
            renderIcon={renderIcon}
            avatarName={avatarName}
            avatarTone={avatarTone}
          />
        )}
      </View>

      {children}

      {onMenu && !selectionMode ? (
        <IconButton
          icon="ellipsis-vertical"
          size={20}
          color={COLORS.gray400}
          onPress={onMenu}
          loading={menuLoading}
        />
      ) : reserveMenuSpace && !selectionMode ? (
        <View className="w-12 h-12" />
      ) : (
        <View className="w-4" />
      )}
    </PressableOpacity>
  );
}
