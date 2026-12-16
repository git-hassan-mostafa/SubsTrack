import type {
  CustomerMonthStatus,
  CustomerPrepaid,
  CustomerStatus,
  LineUsage,
  MonthBill,
  MonthCell,
  MonthEntry,
  MonthStatus,
  PrepaidExpiry,
  SkippedMonth,
  StatusBill,
  StatusCharge,
  StatusCustomer,
  StatusLine,
  StatusSkip,
  UnpaidStartRule,
  UsageMonth,
} from "@shared/core/types";
import { MONTHS } from "@shared/core/constants";
import {
  getCurrentYearMonth,
  shiftBillingMonth,
  toBillingMonth,
} from "@shared/core/utils/date";
import { groupBy } from "@shared/core/utils/groupBy";
import {
  isBeforeStartDate,
  isNotDueYet,
  isNotLateYet,
  isUsageNotLateYet,
} from "@shared/modules/customer/customer-payments/utils/monthDueRules";
import {
  paidUntil,
  prepaidExpiry,
  soonerExpiry,
} from "@shared/modules/customer/customer-payments/utils/paidUntil";
import {
  isEditedUsageBill,
  usageMonthOf,
} from "@shared/modules/customer/customer-payments/utils/usageBill";
import { DEFAULT_UNPAID_START_RULE } from "@shared/modules/admin/tenant-settings/utils/constants";

const NO_USAGE: ReadonlyMap<string, LineUsage> = new Map();

// The ONLY place a month's status is decided — see docs/month-grid.md.
export function buildMonthGrid(
  line: StatusLine,
  bills: MonthBill[],
  skips: SkippedMonth[],
  year: number,
  unpaidRule: UnpaidStartRule = DEFAULT_UNPAID_START_RULE,
  usage: LineUsage | null = null,
): MonthEntry[] {
  return monthCells(line, bills, skips, year, unpaidRule, usage);
}

// The grid over only the fields it reads, so server facts fit (month-grid.md).
export function monthCells<C extends StatusCharge, S extends StatusSkip>(
  line: StatusLine,
  bills: StatusBill<C>[],
  skips: S[],
  year: number,
  unpaidRule: UnpaidStartRule = DEFAULT_UNPAID_START_RULE,
  usage: LineUsage | null = null,
): MonthCell<C, S>[] {
  const { year: cy, month: cm } = getCurrentYearMonth();

  const skipByMonth = new Map<string, S>();
  for (const skip of skips) {
    if (skip.skipped) skipByMonth.set(skip.billingMonth, skip);
  }

  const coverageMap = new Map<
    string,
    { bill: StatusBill<C>; isGroupSecondary: boolean }
  >();
  for (const bill of bills) {
    const { charge } = bill;
    if (!charge.billingMonth) continue;
    const [pYear, pMonthNum] = charge.billingMonth.split("-").map(Number);
    for (let d = 0; d < charge.durationMonths; d++) {
      const date = new Date(pYear, pMonthNum - 1 + d, 1);
      const covYear = date.getFullYear();
      const covMonth = date.getMonth() + 1;
      if (covYear !== year) continue;
      const bm = toBillingMonth(covYear, covMonth);
      coverageMap.set(bm, { bill, isGroupSecondary: d > 0 });
    }
  }

  return Array.from({ length: 12 }, (_, i) => {
    const month = i + 1;
    const billingMonth = toBillingMonth(year, month);
    const label = MONTHS[i];
    const coverage = coverageMap.get(billingMonth) ?? null;
    const bill = coverage?.bill ?? null;
    const isGroupSecondary = coverage?.isGroupSecondary ?? false;

    if (isBeforeStartDate(year, month, line.startDate)) {
      return {
        year,
        month,
        label,
        billingMonth,
        status: "before_start" as MonthStatus,
        charge: null,
        collected: 0,
        isGroupSecondary: false,
        balance: 0,
        skip: null,
        usage: null,
      };
    }

    const collected = bill?.collected ?? 0;
    const isEffectivelyPaid = collected > 0;
    const skip = skipByMonth.get(billingMonth) ?? null;
    const isFuture = year > cy || (year === cy && month > cm);
    const usageMonth: UsageMonth | null =
      usage && !isFuture ? usageMonthOf(usage, billingMonth) : null;

    let status: MonthStatus;
    if (isEffectivelyPaid) {
      status = "paid";
    } else if (bill?.charge.writtenOffAt) {
      status = "written_off";
    } else if (skip) {
      status = "skipped";
    } else if (isFuture) {
      status = "future";
    } else if (usageMonth) {
      const billed =
        usageMonth.kind === "bill" || (!!bill && isEditedUsageBill(bill.charge));
      status = billed ? "unpaid" : "waiting";
    } else if (isNotDueYet(unpaidRule, year, month, line.startDate)) {
      status = "future";
    } else if (line.prepaid) {
      status = "no_service";
    } else {
      status = "unpaid";
    }

    const balance = isEffectivelyPaid ? bill!.charge.amount - collected : 0;

    return {
      year,
      month,
      label,
      billingMonth,
      status,
      charge: bill?.charge ?? null,
      collected,
      isGroupSecondary,
      balance,
      skip: status === "skipped" ? skip : null,
      usage: usageMonth,
    };
  });
}

// A usage bill runs on its own clock; every other month on the tenant's unpaid rule.
function isLateMonth(
  entry: MonthCell<StatusCharge, StatusSkip>,
  line: StatusLine,
  unpaidRule: UnpaidStartRule,
): boolean {
  if (entry.usage) return !isUsageNotLateYet(usageBilledAt(entry, entry.usage));
  return !isNotLateYet(unpaidRule, entry.year, entry.month, line.startDate);
}

// An edited bill with no worked-out bill left counts from its month's end.
function usageBilledAt(entry: Pick<MonthCell, "billingMonth">, usage: UsageMonth): string {
  if (usage.kind === "bill") return usage.bill.billedAt;
  return `${shiftBillingMonth(entry.billingMonth, 1)}T00:00:00`;
}

// A written-off month owes nothing, so it settles a line exactly like money.
function isSettledStatus(status: MonthStatus): boolean {
  return status === "paid" || status === "written_off";
}

// A month with no money that still owes nothing: not due, unbilled usage, or no service.
function owesNothingYet(status: MonthStatus): boolean {
  return status === "future" || status === "waiting" || status === "no_service";
}

// Money reached the bill but not all of it, and nobody wrote the rest off.
function owesRest({ charge, collected }: StatusBill): boolean {
  return (
    collected > 0 &&
    charge.amount - collected > 0 &&
    !charge.voidedAt &&
    !charge.writtenOffAt
  );
}

// The soonest-ending active prepaid line; null = no started prepaid line.
export function customerPrepaid(
  lines: StatusLine[],
  bills: StatusBill[],
): CustomerPrepaid | null {
  const active = lines.filter((line) => line.active);
  let soonest: PrepaidExpiry | null = null;
  for (const line of active) {
    if (!line.prepaid) continue;
    const lineBills = bills.filter((b) => b.charge.customerPlanId === line.id);
    const expiry = prepaidExpiry(paidUntil(paidBillingMonths(lineBills)), line.startDate);
    if (expiry) soonest = soonerExpiry(soonest, expiry);
  }
  return soonest
    ? { ...soonest, everyLine: active.every((line) => line.prepaid) }
    : null;
}

// The only place a customer list badge is decided; "paid" means owes nothing.
export function buildCustomerStatus(
  lines: StatusLine[],
  bills: StatusBill[],
  skips: StatusSkip[],
  unpaidRule: UnpaidStartRule = DEFAULT_UNPAID_START_RULE,
  usageByLine: ReadonlyMap<string, LineUsage> = NO_USAGE,
): CustomerStatus {
  const { year: currentYear, month: currentMonth } = getCurrentYearMonth();
  const notDueLineIds: string[] = [];
  const uncoveredLineIds: string[] = [];
  const unpaidMonths = new Set<string>();
  let overdue = false;
  let anySkipped = false;
  let dueThisMonth = 0;
  let writtenOffThisMonth = 0;
  let inPlay = 0;
  let settled = 0;
  let partlyPaid = 0;

  for (const line of lines) {
    if (!line.active) continue;
    const lineBills = bills.filter((b) => b.charge.customerPlanId === line.id);
    const lineSkips = skips.filter((s) => s.customerPlanId === line.id);
    const startYear = new Date(line.startDate).getFullYear();

    let current: MonthCell<StatusCharge, StatusSkip> | null = null;
    let lineOverdue = false;
    let lineUncovered = false;
    let lineRequired = 0;
    let lineUnpaid = 0;
    for (let year = startYear; year <= currentYear; year++) {
      for (const entry of monthCells(
        line,
        lineBills,
        lineSkips,
        year,
        unpaidRule,
        usageByLine.get(line.id) ?? null,
      )) {
        if (isSettledStatus(entry.status) || entry.status === "unpaid") {
          lineRequired++;
        }
        if (entry.status === "unpaid") {
          lineUnpaid++;
          unpaidMonths.add(entry.billingMonth);
        }
        if (entry.year === currentYear && entry.month >= currentMonth) {
          if (entry.month === currentMonth) current = entry;
          continue;
        }
        if (entry.status !== "unpaid") continue;
        lineUncovered = true;
        if (isLateMonth(entry, line, unpaidRule)) lineOverdue = true;
      }
    }
    if (lineOverdue) overdue = true;
    if (lineUncovered) uncoveredLineIds.push(line.id);
    const lineOwesRest = lineBills.some(owesRest);
    if (lineRequired > 0 || lineOwesRest) {
      inPlay++;
      if (lineUnpaid === 0 && lineOwesRest) partlyPaid++;
      if (lineUnpaid === 0 && !lineOwesRest) settled++;
    }

    if (!current || current.status === "before_start") continue;
    if (current.status === "skipped") {
      anySkipped = true;
      notDueLineIds.push(line.id);
      continue;
    }
    if (owesNothingYet(current.status)) continue;

    dueThisMonth++;
    if (current.status === "written_off") writtenOffThisMonth++;
    if (isSettledStatus(current.status)) notDueLineIds.push(line.id);
  }

  const status: CustomerMonthStatus =
    settled === inPlay
      ? dueThisMonth === 0
        ? anySkipped
          ? "skipped"
          : "not_due_yet"
        : writtenOffThisMonth === dueThisMonth
          ? "written_off"
          : "paid"
      : settled + partlyPaid === inPlay
        ? "partly_paid"
        : settled > 0
          ? "mixed"
          : "unpaid";

  return {
    status,
    overdue,
    planCount: { paid: settled, total: inPlay },
    notDueLineIds,
    uncoveredLineIds,
    unpaidMonths: unpaidMonths.size,
    prepaid: customerPrepaid(lines, bills),
  };
}

export function getCustomerStatuses(
  customers: StatusCustomer[],
  bills: StatusBill[],
  skips: StatusSkip[],
  unpaidRule: UnpaidStartRule = DEFAULT_UNPAID_START_RULE,
  usageByLine: ReadonlyMap<string, LineUsage> = NO_USAGE,
): Map<string, CustomerStatus> {
  const billsByCustomer = groupBy(bills, (b) => b.charge.customerId ?? "");
  const skipsByCustomer = groupBy(skips, (s) => s.customerId);

  const statuses = new Map<string, CustomerStatus>();
  for (const customer of customers) {
    if (!customer.active || !customer.isRegular) continue;
    statuses.set(
      customer.id,
      buildCustomerStatus(
        customer.customerPlans ?? [],
        billsByCustomer.get(customer.id) ?? [],
        skipsByCustomer.get(customer.id) ?? [],
        unpaidRule,
        usageByLine,
      ),
    );
  }
  return statuses;
}

export interface ThisMonthCount {
  due: number;
  unpaid: number;
}

// Dashboard's this-month bar: due = a line owes now, unpaid = one has no money.
export function countThisMonth(
  customers: StatusCustomer[],
  billsByLine: ReadonlyMap<string, StatusBill[]>,
  skips: StatusSkip[],
  unpaidRule: UnpaidStartRule = DEFAULT_UNPAID_START_RULE,
  usageByLine: ReadonlyMap<string, LineUsage> = NO_USAGE,
): ThisMonthCount {
  const { year, month } = getCurrentYearMonth();
  const skipsByLine = groupBy(skips, (s) => s.customerPlanId);
  const count: ThisMonthCount = { due: 0, unpaid: 0 };
  for (const customer of customers) {
    if (!customer.active || !customer.isRegular) continue;
    const owing = (customer.customerPlans ?? [])
      .filter((line) => line.active)
      .map(
        (line) =>
          monthCells(
            line,
            billsByLine.get(line.id) ?? [],
            skipsByLine.get(line.id) ?? [],
            year,
            unpaidRule,
            usageByLine.get(line.id) ?? null,
          )[month - 1].status,
      )
      .filter((status) => status === "unpaid" || isSettledStatus(status));
    if (owing.length === 0) continue;
    count.due++;
    if (owing.includes("unpaid")) count.unpaid++;
  }
  return count;
}

// Reports' aging counts the same months the list's "unpaid months" filter reads.
export function getOverdueMonthCounts(
  customers: (Omit<StatusCustomer, "customerPlans"> & {
    customerPlans?: (StatusLine & { cancelledAt: string | null })[];
  })[],
  bills: StatusBill[],
  skips: StatusSkip[],
  unpaidRule: UnpaidStartRule = DEFAULT_UNPAID_START_RULE,
  usageByLine: ReadonlyMap<string, LineUsage> = NO_USAGE,
): Map<string, number> {
  const live = customers.map((customer) => ({
    ...customer,
    customerPlans: (customer.customerPlans ?? []).filter(
      (line) => !line.cancelledAt,
    ),
  }));
  const counts = new Map<string, number>();
  for (const [id, status] of getCustomerStatuses(
    live,
    bills,
    skips,
    unpaidRule,
    usageByLine,
  )) {
    if (status.unpaidMonths > 0) counts.set(id, status.unpaidMonths);
  }
  return counts;
}

// Overdue months only — never the pay-order gate's input (gotcha #81b).
export function unpaidBillingMonths(
  line: StatusLine,
  lineBills: StatusBill[],
  lineSkips: StatusSkip[],
  unpaidRule: UnpaidStartRule = DEFAULT_UNPAID_START_RULE,
  usage: LineUsage | null = null,
): string[] {
  const { year: currentYear } = getCurrentYearMonth();
  const months: string[] = [];
  for (
    let year = new Date(line.startDate).getFullYear();
    year <= currentYear;
    year++
  ) {
    for (const entry of monthCells(
      line,
      lineBills,
      lineSkips,
      year,
      unpaidRule,
      usage,
    )) {
      if (entry.status === "unpaid") months.push(entry.billingMonth);
    }
  }
  return months;
}

// Every month money has not reached yet, future ones too; a waiting month never blocks.
export function uncoveredBillingMonths(
  line: StatusLine,
  lineBills: StatusBill[],
  lineSkips: StatusSkip[],
  unpaidRule: UnpaidStartRule = DEFAULT_UNPAID_START_RULE,
  throughYear?: number,
  usage: LineUsage | null = null,
): string[] {
  const { year: currentYear } = getCurrentYearMonth();
  const covered = paidBillingMonths(lineBills);
  const lastCovered = covered.length > 0 ? covered[covered.length - 1] : null;
  const endYear = Math.max(
    currentYear,
    lastCovered ? Number(lastCovered.slice(0, 4)) : currentYear,
    throughYear ?? currentYear,
  );

  const months: string[] = [];
  for (
    let year = new Date(line.startDate).getFullYear();
    year <= endYear;
    year++
  ) {
    for (const entry of monthCells(
      line,
      lineBills,
      lineSkips,
      year,
      unpaidRule,
      usage,
    )) {
      if (entry.status === "unpaid" || entry.status === "future") {
        months.push(entry.billingMonth);
      }
    }
  }
  return months;
}

export function paidBillingMonths(lineBills: StatusBill[]): string[] {
  return [...buildCoverageSet(lineBills)].sort();
}

// Money decides coverage, never a row existing — an empty bill covers nothing.
function buildCoverageSet(bills: StatusBill[]): Set<string> {
  const covered = new Set<string>();
  for (const { charge, collected } of bills) {
    if (charge.voidedAt !== null || collected === 0 || !charge.billingMonth)
      continue;
    const [pYear, pMonthNum] = charge.billingMonth.split("-").map(Number);
    for (let d = 0; d < charge.durationMonths; d++) {
      const date = new Date(pYear, pMonthNum - 1 + d, 1);
      covered.add(toBillingMonth(date.getFullYear(), date.getMonth() + 1));
    }
  }
  return covered;
}
