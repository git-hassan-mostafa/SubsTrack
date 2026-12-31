import { View } from "react-native";
import { useTranslation } from "react-i18next";
import { Text } from "@/src/shared/components/Text";
import { FigureRow } from "@/src/shared/components/FigureRow";
import { PressableOpacity } from "@/src/shared/components/PressableOpacity";
import { DirectionalIcon } from "@/src/shared/components/DirectionalIcon";
import { MONTHS } from "@shared/core/constants";
import type { Currency, DashboardMetrics } from "@shared/core/types";
import { formatMoney } from "@shared/core/utils/currency";
import {
  revenueHero,
  type RevenueMixPart,
} from "@shared/modules/dashboard/utils/dashboardView";
import {
  formatKpiValue,
  formatKpiValues,
  money,
} from "@shared/modules/reports/utils/reportKpis";
import { COLORS } from "@/src/shared/constants";

const TABULAR = { fontVariant: ["tabular-nums" as const] };

const CARD_GRADIENT = {
  experimental_backgroundImage:
    "linear-gradient(135deg, #2f36a8 0%, #5a5fe0 100%)",
} as const;

const MIX_DOT: Record<RevenueMixPart["key"], string> = {
  subscriptions: "bg-primary",
  sales: "bg-violet-600",
  manual: "bg-warning",
};

interface Props {
  metrics: DashboardMetrics;
  isAdmin: boolean;
  displayCurrency: Currency | null;
  onPress?: () => void;
}

// what shows here and every figure come from revenueHero
export function RevenueHeroCard({
  metrics,
  isAdmin,
  displayCurrency,
  onPress,
}: Props) {
  const { t } = useTranslation();
  const hero = revenueHero(metrics, isAdmin);
  const fmt = (usd: number) => formatMoney(usd, null, displayCurrency);

  const now = new Date();
  const monthLabel = t(`months.${MONTHS[now.getMonth()]}`);
  const changeUp = (hero.changePct ?? 0) >= 0;
  const toCollectSplit = hero.toCollectMix
    .map((part) => `${t(part.labelKey)} ${fmt(part.usd)}`)
    .join(" · ");
  const expenseSplit = t(
    "dashboard.expense_breakdown",
    formatKpiValues(
      {
        stock: money(metrics.stockExpenses),
        other: money(metrics.customExpenses),
      },
      displayCurrency,
    ),
  );

  return (
    <View className="pb-2">
      <PressableOpacity
        onPress={onPress}
        disabled={!onPress}
        ripple={onPress ? "bounded" : "none"}
        rippleColor={COLORS.rippleOnDark}
        accessibilityRole={onPress ? "button" : undefined}
        containerClassName="mx-6 rounded-[28px] bg-primary"
      >
        <View style={CARD_GRADIENT} className="p-5">
          <View className="flex-row items-center gap-2">
            <Text
              fontWeight="Medium"
              numberOfLines={1}
              className="flex-1 text-sm text-white/80"
            >
              {t("dashboard.monthly_collected", {
                month: monthLabel,
                year: now.getFullYear(),
              })}
            </Text>
            {onPress ? (
              <View className="flex-row items-center gap-0.5">
                <Text fontWeight="SemiBold" className="text-sm text-white">
                  {t("reports.title")}
                </Text>
                <DirectionalIcon
                  name="chevron-forward"
                  size={14}
                  color={COLORS.white}
                />
              </View>
            ) : null}
          </View>
          <Text
            fontWeight="Bold"
            className="text-[42px] leading-[56px] text-white mt-1"
            style={TABULAR}
            numberOfLines={1}
            adjustsFontSizeToFit
            minimumFontScale={0.5}
          >
            {fmt(hero.revenueUsd)}
          </Text>
          {hero.changePct !== null ? (
            <Text className="text-sm text-white/80">
              <Text fontWeight="SemiBold" className="text-sm text-white">
                {`${changeUp ? "↑" : "↓"} ${Math.abs(hero.changePct)}% `}
              </Text>
              {t("dashboard.vs_last_month")}
            </Text>
          ) : null}
          <View className="bg-white/25 rounded-full h-2 overflow-hidden mt-5">
            <View
              className="bg-white rounded-full h-full"
              style={{ width: `${hero.collectedPct}%` }}
            />
          </View>
          <View className="flex-row items-center justify-between gap-3 mt-2">
            <Text className="flex-1 text-[13px] text-white/80">
              {t("dashboard.paid_of_active", {
                paid: hero.paid,
                total: hero.due,
              })}
            </Text>
            <Text
              fontWeight="SemiBold"
              className="text-[13px] text-white"
              accessibilityLabel={`${t("dashboard.collection_progress")} ${hero.collectedPct}%`}
            >
              {hero.collectedPct}%
            </Text>
          </View>
        </View>
      </PressableOpacity>

      {hero.mix.length > 0 ? (
        <View className="flex-row gap-2 px-6 pt-5 pb-2">
          {hero.mix.map((part) => (
            <View key={part.key} className="flex-1">
              <View className="flex-row items-center gap-1">
                <View className={`w-2 h-2 rounded-full ${MIX_DOT[part.key]}`} />
                <Text
                  className="flex-1 text-[13px] text-gray-600"
                  numberOfLines={1}
                  adjustsFontSizeToFit
                  minimumFontScale={0.92}
                >
                  {t(part.labelKey)}
                </Text>
              </View>
              <Text
                fontWeight="SemiBold"
                className="text-[17px] leading-[26px] text-ink"
                style={TABULAR}
                numberOfLines={1}
                adjustsFontSizeToFit
                minimumFontScale={0.7}
              >
                {fmt(part.usd)}
              </Text>
            </View>
          ))}
        </View>
      ) : null}

      <View className="pt-2">
        {hero.showExpenses ? (
          <FigureRow
            icon="trending-down-outline"
            tone="warning"
            label={t("dashboard.expenses_label")}
            sub={expenseSplit}
            value={fmt(Math.abs(hero.expensesUsd))}
          />
        ) : null}
        {hero.showToCollect ? (
          <FigureRow
            icon="hourglass-outline"
            tone="danger"
            label={t("dashboard.total_to_collect")}
            sub={toCollectSplit}
            value={fmt(hero.toCollectUsd)}
          />
        ) : null}
        {hero.unpricedLines > 0 ? (
          <Text className="px-6 pb-2 text-[13px] text-gray-500">
            {t("dashboard.unpriced_not_counted", { count: hero.unpricedLines })}
          </Text>
        ) : null}
        {hero.showExpenses ? (
          <FigureRow
            icon="stats-chart-outline"
            tone={hero.netUsd < 0 ? "danger" : "success"}
            label={t("dashboard.net_income")}
            value={formatKpiValue(money(hero.netUsd), displayCurrency)}
          />
        ) : null}
      </View>
    </View>
  );
}
