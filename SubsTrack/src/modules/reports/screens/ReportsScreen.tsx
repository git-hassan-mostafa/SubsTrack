import { useEffect, useMemo, useState } from "react";
import { View } from "react-native";
import { useSharedValue } from "react-native-reanimated";
import { Screen } from "@/src/shared/components/Screen";
import { useTranslation } from "react-i18next";
import { PageHeader } from "@/src/shared/components/PageHeader";
import { SwipePager } from "@/src/shared/components/pager/SwipePager";
import { PeriodPicker } from "@/src/shared/components/PeriodPicker";
import { ResponsiveContainer } from "@/src/shared/components/ResponsiveContainer";
import {
  SegmentedTabs,
  type Segment,
} from "@/src/shared/components/SegmentedTabs";
import { useEffectiveBranchFilter } from "@shared/shared/hooks/useEffectiveBranchFilter";
import { useCurrencySlice } from "@shared/state/hooks/useCurrencySlice";
import { useDisplayCurrency } from "@shared/state/hooks/useDisplayCurrency";
import { useReportsStore } from "@shared/modules/reports/state/reportsStore";
import type { ReportSection as SectionKey } from "@shared/modules/reports/state/reportsStore";
import { ReportSection } from "../components/ReportSection";
import { MoneyReport } from "./sections/MoneyReport";
import { DebtsReport } from "./sections/DebtsReport";
import { useReportExport } from "../hooks/useReportExport";

// admin-only: the tab itself is hidden for other roles
export function ReportsScreen() {
  const { t } = useTranslation();
  const currencies = useCurrencySlice((s) => s.items);
  const getCurrencies = useCurrencySlice((s) => s.getCurrencies);

  const period = useReportsStore((s) => s.period);
  const section = useReportsStore((s) => s.section);
  const money = useReportsStore((s) => s.money);
  const debts = useReportsStore((s) => s.debts);
  const loading = useReportsStore((s) => s.loading);
  const error = useReportsStore((s) => s.error);
  const setPeriod = useReportsStore((s) => s.setPeriod);
  const setSection = useReportsStore((s) => s.setSection);
  const fetchSection = useReportsStore((s) => s.fetchSection);
  const refresh = useReportsStore((s) => s.refresh);
  const clearError = useReportsStore((s) => s.clearError);

  const branchFilter = useEffectiveBranchFilter();
  const [exportError, setExportError] = useState<string | null>(null);
  const { exporting, exportSection } = useReportExport();

  useEffect(() => {
    void fetchSection();
  }, [branchFilter, fetchSection]);

  useEffect(() => {
    void getCurrencies();
  }, [getCurrencies]);

  const displayCurrency = useDisplayCurrency();

  const segments: Segment<SectionKey>[] = useMemo(
    () => [
      { key: "money", label: t("reports.section_money") },
      { key: "debts", label: t("reports.section_debts") },
    ],
    [t],
  );

  const at = segments.findIndex((seg) => seg.key === section);
  const position = useSharedValue(at);

  const openSection = (next: SectionKey) => void setSection(next);

  const data = section === "money" ? money : debts;

  const onExport = async () => {
    setExportError(null);
    const ok = await exportSection(section, period, money, debts, currencies);
    if (!ok) setExportError(t("reports.export_failed"));
  };

  const clearErrors = () => {
    setExportError(null);
    clearError();
  };

  const renderSection = (key: string) => {
    const shown = key === section;
    const held = key === "money" ? money : debts;
    const failure = shown ? (exportError ?? error) : null;
    return (
      <ReportSection
        loading={(shown && loading) || (!held && !failure)}
        error={failure}
        onClearError={clearErrors}
        onRefresh={refresh}
        empty={!held}
      >
        {key === "money" && money ? (
          <MoneyReport
            data={money}
            currencies={currencies}
            displayCurrency={displayCurrency}
          />
        ) : null}
        {key === "debts" && debts ? (
          <DebtsReport
            data={debts}
            currencies={currencies}
            displayCurrency={displayCurrency}
          />
        ) : null}
      </ReportSection>
    );
  };

  return (
    <Screen edges={[]}>
      <PageHeader
        title={t("reports.title")}
        iconActions={
          data && !exporting
            ? [
                {
                  key: "export",
                  icon: "download-outline",
                  label: t("reports.export"),
                  onPress: onExport,
                },
              ]
            : undefined
        }
      />

      <ResponsiveContainer>
        <View className="py-3 gap-3">
          <PeriodPicker value={period} onChange={setPeriod} />
          <View className="px-6">
            <SegmentedTabs<SectionKey>
              value={section}
              onChange={openSection}
              segments={segments}
              position={position}
            />
          </View>
        </View>
      </ResponsiveContainer>

      <SwipePager
        pages={segments.map((seg) => seg.key)}
        index={at}
        onIndexChange={(next) => openSection(segments[next].key)}
        renderPage={renderSection}
        position={position}
      />
    </Screen>
  );
}
