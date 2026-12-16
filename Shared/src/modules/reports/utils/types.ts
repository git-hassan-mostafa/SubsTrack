import type { BranchFilter } from "@shared/core/constants";
import type {
  CashRow,
  Customer,
  CustomerDebts,
  DebtsView,
  ExpenseItem,
  Sale,
} from "@shared/core/types";
import type { ReportPeriod } from "@shared/core/utils/dateRange";
import type { Entry } from "./aggregate";

export interface ReportsFilter {
  period: ReportPeriod;
  branchFilter: BranchFilter;
}

// What the drill-down sheet renders — deliberately source-agnostic, so one
// sheet serves a stream row, a category row and a debtor alike.
export interface RecordRow {
  id: string;
  title: string;
  subtitle: string | null;
  date: string;
  amount: number;
  currencyId: string | null;
  ratePerUsdSnapshot: number;
  customerId?: string | null;
}

export interface MoneyReport {
  cash: CashRow[];
  expenses: ExpenseItem[];
  prevCash: CashRow[];
  prevExpenses: ExpenseItem[];
  collectedUsd: number;
  spentUsd: number;
  netUsd: number;
  prevCollectedUsd: number;
  prevSpentUsd: number;
  prevNetUsd: number;
  streamEntries: Entry[];
  categoryEntries: Entry[];
  byCurrency: { currencyId: string | null; amount: number; usd: number }[];
}

// How far behind a customer is, in whole months.
export interface AgingRow {
  customerId: string;
  customerName: string;
  months: number;
}

export interface DebtsReport {
  outstandingUsd: number;
  writtenOffUsd: number;
  debtorCount: number;
  debtors: CustomerDebts[];
  topDebtors: CustomerDebts[];
  categoryEntries: Entry[];
  collected: CashRow[];
  collectedUsd: number;
  prevCollectedUsd: number;
  aging: AgingRow[];
}

// Every customer, active or not, with every service line — the period is applied in memory.
export interface CustomersReport {
  customers: Customer[];
}

// Owed now (To collect, gotcha #184); the period never scopes it.
export type OwedReport = Pick<DebtsView, "customers">;

export interface SalesReport {
  sales: Sale[];
  prevSales: Sale[];
}
