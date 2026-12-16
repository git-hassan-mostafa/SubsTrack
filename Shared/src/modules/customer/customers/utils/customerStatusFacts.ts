import type {
  ChargeKind,
  Customer,
  CustomerPlan,
  OpenItem,
  Plan,
  PriceHistory,
  StatusBill,
  StatusCustomer,
  StatusLine,
  StatusReading,
  StatusSkip,
  LineUsage,
  UnpaidStartRule,
} from "@shared/core/types";
import { balanceUsd, isDebtItem } from "@shared/modules/ledger/utils/debtRule";
import type { RateCurrency } from "@shared/modules/ledger/utils/mergeOwed";
import { priceHistoryOf } from "@shared/modules/customer/customer-plans/utils/priceHistory";
import { numberOrNull } from "@shared/core/utils/numberOrNull";
import { usageOf } from "@shared/modules/admin/plans/utils/mapper";
import { usageByLineOf } from "@shared/modules/customer/customer-payments/utils/usageBill";

export type WireCustomer = [
  id: string,
  name: string,
  phoneNumber: string | null,
  address: string | null,
  area: string | null,
  active: boolean,
  isRegular: boolean,
  portalEnabled?: boolean,
  createdAt?: string,
  lastPaidAt?: string | null,
  assignedUserId?: string | null,
];

export type WireBill = [
  billingMonth: string,
  durationMonths: number,
  amount: number,
  paid: number,
  writtenOffAt?: string | null,
  computedAmount?: number | null,
];

export type WireLine = [
  id: string,
  customerId: string,
  startDate: string,
  active: boolean,
  bills: WireBill[],
  skippedMonths: string[],
  planId?: string | null,
  customPrice?: number | null,
  customCurrencyId?: string | null,
  startReading?: number | null,
  prepaid?: boolean | null,
];

export type WireReading = [
  customerPlanId: string,
  billingMonth: string,
  reading: number | null,
  units: number | null,
  oldMeterFinal: number | null,
  newMeterStart: number | null,
  newMeterNumber: string | null,
  recordedAt: string,
];

export type WireDebt = [
  customerId: string,
  kind: ChargeKind,
  balance: number,
  paid: number,
  ratePerUsdSnapshot: number,
  customerPlanId?: string | null,
  billingMonth?: string | null,
];

export type WirePlan = [
  id: string,
  name: string,
  price: number | null,
  isCustomPrice: boolean,
  durationMonths: number,
  currencyId: string | null,
  branchId: string | null,
  tenantId: string,
  createdAt: string,
  billingType?: "fixed" | "usage" | null,
  usageEntry?: "reading" | "direct" | null,
  unitName?: string | null,
  feeName?: string | null,
  highUsagePercent?: number | null,
  prepaid?: boolean | null,
];

export type WireCurrency = [id: string, ratePerUsd: number];

export type WirePlanChange = [
  id: string,
  planId: string,
  fromMonth: string | null,
  price: number | null,
  currencyId: string | null,
  durationMonths: number,
  isCustomPrice: boolean,
  createdAt: string,
  fixedFee?: number | null,
];

export type WireLineChange = [
  id: string,
  customerId: string,
  customerPlanId: string,
  fromMonth: string | null,
  customPrice: number | null,
  customCurrencyId: string | null,
  createdAt: string,
];

// What `customer_status_facts()` returns; positional rows keep it small.
export interface CustomerStatusFactsWire {
  customers: WireCustomer[];
  lines: WireLine[];
  debts: WireDebt[];
  plans?: WirePlan[];
  currencies?: WireCurrency[];
  planChanges?: WirePlanChange[];
  specialPriceChanges?: WireLineChange[];
  readings?: WireReading[];
}

export type StatusListLine = StatusLine &
  Pick<CustomerPlan, "planId" | "customPrice" | "customCurrencyId" | "startReading"> & {
    plan: Plan | null;
  };

export type StatusListCustomer = Omit<StatusCustomer, "customerPlans"> &
  Pick<
    Customer,
    "name" | "phoneNumber" | "address" | "area" | "portalEnabled" | "createdAt" | "assignedUserId"
  > & {
    customerPlans: StatusListLine[];
    lastPaidAt: string | null;
  };

export type OpenBillFact = Pick<
  OpenItem,
  | "customerId"
  | "kind"
  | "balance"
  | "paid"
  | "ratePerUsdSnapshot"
  | "customerPlanId"
  | "billingMonth"
>;

export interface CustomerStatusFacts {
  customers: StatusListCustomer[];
  bills: StatusBill[];
  skips: StatusSkip[];
  open: OpenBillFact[];
  debtUsd: Map<string, number>;
  prices: PriceHistory;
  usageByLine: Map<string, LineUsage>;
  currencies: RateCurrency[];
  unpaidRule: UnpaidStartRule;
}

function readPlans(wire: WirePlan[]): Plan[] {
  return wire.map(
    ([
      id,
      name,
      price,
      isCustomPrice,
      durationMonths,
      currencyId,
      branchId,
      tenantId,
      createdAt,
      billingType,
      usageEntry,
      unitName,
      feeName,
      highUsagePercent,
      prepaid,
    ]) => ({
      id,
      name,
      price: numberOrNull(price),
      isCustomPrice,
      durationMonths,
      currencyId,
      branchId,
      tenantId,
      createdAt,
      usage: usageOf({
        billing_type: billingType ?? null,
        usage_entry: usageEntry ?? null,
        unit_name: unitName ?? null,
        fee_name: feeName ?? null,
        high_usage_percent: highUsagePercent ?? null,
      }),
      prepaid: prepaid === true,
    }),
  );
}

function readPrices(wire: CustomerStatusFactsWire): PriceHistory {
  return priceHistoryOf({
    planChanges: (wire.planChanges ?? []).map(
      ([id, planId, fromMonth, price, currencyId, durationMonths, isCustomPrice, createdAt, fixedFee]) => ({
        id,
        planId,
        fromMonth,
        price: numberOrNull(price),
        currencyId,
        durationMonths,
        isCustomPrice,
        fixedFee: numberOrNull(fixedFee),
        createdAt,
      }),
    ),
    lineChanges: (wire.specialPriceChanges ?? []).map(
      ([id, customerId, customerPlanId, fromMonth, customPrice, customCurrencyId, createdAt]) => ({
        id,
        customerId,
        customerPlanId,
        fromMonth,
        customPrice: numberOrNull(customPrice),
        customCurrencyId,
        createdAt,
      }),
    ),
  });
}

function readReadings(
  wire: WireReading[],
): (StatusReading & { customerPlanId: string })[] {
  return wire.map(
    ([customerPlanId, billingMonth, reading, units, oldMeterFinal, newMeterStart, newMeterNumber, recordedAt]) => ({
      customerPlanId,
      billingMonth,
      reading: numberOrNull(reading),
      units: numberOrNull(units),
      meterChange:
        oldMeterFinal === null || newMeterStart === null
          ? null
          : {
              oldMeterFinal: Number(oldMeterFinal),
              newMeterStart: Number(newMeterStart),
              newMeterNumber,
            },
      recordedAt,
    }),
  );
}

export function readCustomerStatusFacts(
  wire: CustomerStatusFactsWire,
  unpaidRule: UnpaidStartRule,
): CustomerStatusFacts {
  const plans = readPlans(wire.plans ?? []);
  const planById = new Map(plans.map((p) => [p.id, p]));
  const customers = new Map<string, StatusListCustomer>();
  for (const [
    id,
    name,
    phoneNumber,
    address,
    area,
    active,
    isRegular,
    portalEnabled = false,
    createdAt = "",
    lastPaidAt = null,
    assignedUserId = null,
  ] of wire.customers) {
    customers.set(id, {
      id,
      name,
      phoneNumber,
      address,
      area,
      active,
      isRegular,
      portalEnabled,
      createdAt,
      lastPaidAt,
      assignedUserId,
      customerPlans: [],
    });
  }

  const bills: StatusBill[] = [];
  const skips: StatusSkip[] = [];
  for (const [
    id,
    customerId,
    startDate,
    active,
    lineBills,
    skipped,
    planId = null,
    customPrice = null,
    customCurrencyId = null,
    startReading = null,
    prepaid = false,
  ] of wire.lines) {
    customers.get(customerId)?.customerPlans.push({
      id,
      startDate,
      active,
      planId,
      customPrice: numberOrNull(customPrice),
      customCurrencyId,
      startReading: numberOrNull(startReading),
      prepaid: prepaid === true,
      plan: planId ? (planById.get(planId) ?? null) : null,
    });
    for (const [
      billingMonth,
      durationMonths,
      amount,
      paid,
      writtenOffAt = null,
      computedAmount = null,
    ] of lineBills) {
      bills.push({
        charge: {
          customerId,
          customerPlanId: id,
          billingMonth,
          durationMonths,
          amount: Number(amount),
          voidedAt: null,
          writtenOffAt,
          usage:
            computedAmount === null
              ? null
              : { computedAmount: Number(computedAmount) },
        },
        collected: Number(paid),
      });
    }
    for (const billingMonth of skipped) {
      skips.push({
        customerId,
        customerPlanId: id,
        billingMonth,
        skipped: true,
      });
    }
  }

  const open: OpenBillFact[] = [];
  const debtUsd = new Map<string, number>();
  for (const [
    customerId,
    kind,
    balance,
    paid,
    rate,
    customerPlanId = null,
    billingMonth = null,
  ] of wire.debts) {
    const fact: OpenBillFact = {
      customerId,
      kind,
      balance: Number(balance),
      paid: Number(paid),
      ratePerUsdSnapshot: Number(rate),
      customerPlanId,
      billingMonth,
    };
    open.push(fact);
    if (!isDebtItem(kind, fact.paid)) continue;
    const usd = balanceUsd(fact.balance, fact.ratePerUsdSnapshot);
    debtUsd.set(customerId, (debtUsd.get(customerId) ?? 0) + usd);
  }

  const prices = readPrices(wire);
  const customerList = [...customers.values()];
  return {
    customers: customerList,
    bills,
    skips,
    open,
    debtUsd,
    prices,
    usageByLine: usageByLineOf(
      customerList.flatMap((c) => c.customerPlans),
      readReadings(wire.readings ?? []),
      prices,
    ),
    currencies: (wire.currencies ?? []).map(([id, ratePerUsd]) => ({
      id,
      ratePerUsd: Number(ratePerUsd),
    })),
    unpaidRule,
  };
}
