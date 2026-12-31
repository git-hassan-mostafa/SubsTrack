import { memo } from "react";
import { View } from "react-native";
import { Ionicons } from "@expo/vector-icons";
import { useTranslation } from "react-i18next";
import {
  CardAmount,
  CardChips,
  CardSubtitle,
  CardTitle,
} from "@/src/shared/components/CardText";
import type { TFunction } from "i18next";
import type { Customer, CustomerStatus } from "@shared/core/types";
import { COLORS } from "@/src/shared/constants";
import { EntityCard } from "@/src/shared/components/EntityCard";
import { Chip, type ChipTone } from "@/src/shared/components/Chip";
import { planSummary as linesSummary } from "@shared/modules/customer/customer-plans/utils/lineLabel";
import { customerPills, type CustomerPill } from "@shared/modules/customer/customers/utils/customerPills";
import { prepaidPillLabel } from "@shared/modules/customer/customer-payments/utils/prepaidText";

interface Props {
  customer: Customer;
  status: CustomerStatus | null;
  toCollectLabel?: string | null;
  assignedLabel?: string | null;
  onPress: (customer: Customer) => void;
  onMenu: (customer: Customer) => void;
  menuLoading?: boolean;
  selectionMode?: boolean;
  selected?: boolean;
  onToggleSelect?: (customer: Customer) => void;
  onEnterSelection?: (customer: Customer) => void;
}

interface CardChip {
  key: string;
  text: string;
  tone: ChipTone;
}

function expiryLabel(t: TFunction, s: CustomerStatus | null): string {
  return s?.prepaid ? prepaidPillLabel(t, s.prepaid) : "";
}

const PILL_STYLES: Record<
  CustomerPill,
  {
    label: (t: TFunction, s: CustomerStatus | null) => string;
    tone: ChipTone;
  }
> = {
  inactive: {
    label: (t) => t("common.inactive"),
    tone: "gray",
  },
  non_regular: {
    label: (t) => t("customers.non_regular"),
    tone: "indigo",
  },
  paid: {
    label: (t) => t("common.paid"),
    tone: "emerald",
  },
  written_off: {
    label: (t) => t("payments.written_off_badge"),
    tone: "orange",
  },
  partly_paid: {
    label: (t) => t("customers.partly_paid"),
    tone: "amber",
  },
  mixed: {
    label: (t, s) =>
      t("customers.plans_paid_count", {
        paid: s?.planCount.paid ?? 0,
        total: s?.planCount.total ?? 0,
      }),
    tone: "amber",
  },
  unpaid: {
    label: (t) => t("dashboard.unpaid"),
    tone: "red",
  },
  skipped: {
    label: (t) => t("payments.skip.skipped_label"),
    tone: "gray",
  },
  not_due_yet: {
    label: (t) => t("payments.not_due_yet_label"),
    tone: "sky",
  },
  overdue: {
    label: (t) => t("customers.overdue"),
    tone: "red",
  },
  paid_until: {
    label: expiryLabel,
    tone: "emerald",
  },
  expiring: {
    label: expiryLabel,
    tone: "amber",
  },
  expired: {
    label: expiryLabel,
    tone: "gray",
  },
  to_collect: {
    label: (t) => t("customers.to_collect"),
    tone: "amber",
  },
};

const WHY_OWED: CustomerPill[] = ["overdue", "unpaid", "partly_paid"];

// the word saying why money is owed comes first and colours the avatar
function buildChips(
  customer: Customer,
  status: CustomerStatus | null,
  owes: boolean,
  t: TFunction,
): CardChip[] {
  const pills = customerPills(customer, status, owes);
  const why = WHY_OWED.find((pill) => pills.includes(pill)) ?? "to_collect";
  const others = pills.filter((pill) => pill !== why && pill !== "to_collect");
  const ordered = owes ? [why, ...others] : pills;
  return ordered.map((pill) => ({
    key: pill,
    text: PILL_STYLES[pill].label(t, status),
    tone: PILL_STYLES[pill].tone,
  }));
}

// isolated left-to-right, or Arabic text flips the phone's digit groups
function subtitleOf(plans: string, phone: string | null): string {
  const phoneText = phone ? `\u2066${phone}\u2069` : "";
  return [plans, phoneText].filter(Boolean).join(" · ");
}

export const CustomerCard = memo(function CustomerCard({
  customer,
  status,
  toCollectLabel = null,
  assignedLabel = null,
  onPress,
  onMenu,
  menuLoading = false,
  selectionMode = false,
  selected = false,
  onToggleSelect,
  onEnterSelection,
}: Props) {
  const { t } = useTranslation();

  const subtitle = subtitleOf(linesSummary(customer, t), customer.phoneNumber);

  const chips = buildChips(customer, status, toCollectLabel !== null, t);

  return (
    <EntityCard
      avatarName={customer.name}
      avatarTone={chips[0]?.tone ?? "gray"}
      onPress={() => onPress(customer)}
      onMenu={() => onMenu(customer)}
      menuLoading={menuLoading}
      selectionMode={selectionMode}
      selected={selected}
      onToggleSelect={() => onToggleSelect?.(customer)}
      onEnterSelection={
        onEnterSelection ? () => onEnterSelection(customer) : undefined
      }
    >
      <View className="flex-1">
        <View className="flex-row items-center gap-3">
          <CardTitle className="flex-1" numberOfLines={1}>
            {customer.name}
          </CardTitle>
          {toCollectLabel ? (
            <CardAmount numberOfLines={1}>{toCollectLabel}</CardAmount>
          ) : null}
        </View>
        {subtitle ? (
          <CardSubtitle numberOfLines={1}>{subtitle}</CardSubtitle>
        ) : null}
        {chips.length > 0 ? (
          <CardChips>
            {chips.map((chip) => (
              <Chip key={chip.key} text={chip.text} tone={chip.tone} />
            ))}
          </CardChips>
        ) : null}
        {assignedLabel ? (
          <View className="flex-row items-center">
            <Ionicons name="person-outline" size={12} color={COLORS.gray500} />
            <CardSubtitle className="ms-1 flex-1" numberOfLines={1}>
              {assignedLabel}
            </CardSubtitle>
          </View>
        ) : null}
      </View>
    </EntityCard>
  );
});
