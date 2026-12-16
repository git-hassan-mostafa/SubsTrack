import { repositories } from "@shared/core/runtime/repositories";
import type { Customer, UserRole } from "@shared/core/types";
import { PAGE_SIZE, type BranchFilter } from "@shared/core/constants";
import i18n from "@shared/core/i18n";
import billingService from "@shared/modules/admin/billing/services/BillingService";
import type { QuotaPair } from "@shared/modules/admin/billing/utils/types";
import { getTodayDateString } from "@shared/core/utils/date";
import userService from "@shared/modules/admin/users/services/UserService";
import type { CreateCustomerPayload } from "@shared/modules/customer/customers/repository/ICustomerRepository";
import { mapDbCustomerToCustomer } from "@shared/modules/customer/customers/utils/mapper";
import {
  assigneeBlockKey,
  canAssignStaff,
  pendingAssignment,
  type PendingAssignment,
  type StaffFacts,
} from "@shared/modules/customer/customers/utils/assignedStaff";
import type {
  CustomerStatusList,
  CustomerStatusRequest,
} from "@shared/modules/customer/customers/utils/types";

export type CustomerInput = Pick<
  Customer,
  | "name"
  | "phoneNumber"
  | "address"
  | "area"
  | "notes"
  | "locationUrl"
  | "branchId"
  | "isRegular"
  | "portalPassword"
  | "portalEnabled"
  | "assignedUserId"
>;

// Short because staff read it out over the phone to the customer.
export const MIN_PORTAL_PASSWORD_LENGTH = 4;

class CustomerService {
  async getCustomers(
    page: number,
    searchQuery?: string,
    branchFilter: BranchFilter = null,
  ): Promise<{ customers: Customer[]; hasMore: boolean; activeCount: number }> {
    const [rows, activeCount] = await Promise.all([
      repositories().customer.findAll(page, searchQuery, branchFilter),
      repositories().customer.countActive(branchFilter),
    ]);
    return {
      customers: rows.map(mapDbCustomerToCustomer),
      hasMore: rows.length >= PAGE_SIZE,
      activeCount,
    };
  }

  // A picker page: skips the active count getCustomers pays for on every call.
  async searchCustomers(
    page: number,
    searchQuery: string,
    branchFilter: BranchFilter = null,
  ): Promise<Customer[]> {
    const rows = await repositories().customer.findAll(page, searchQuery, branchFilter);
    return rows.map(mapDbCustomerToCustomer);
  }

  // One filtered page, worked out on the server over every customer.
  async getCustomerStatusPage(
    query: Omit<CustomerStatusRequest, "today">,
  ): Promise<CustomerStatusList> {
    const page = await repositories().customerStatus.findPage({
      ...query,
      today: getTodayDateString(),
    });
    return {
      rows: page.rows.map((row) => ({
        customer: mapDbCustomerToCustomer(row.customer),
        status: row.status,
        debtUsd: row.debtUsd,
        toCollectUsd: row.toCollectUsd,
      })),
      total: page.total,
    };
  }

  async getCustomer(id: string): Promise<Customer> {
    const row = await repositories().customer.findById(id);
    return mapDbCustomerToCustomer(row);
  }

  // A null filter is tenant-wide, which is the scope the allowance caps.
  async countActive(branchFilter: BranchFilter = null): Promise<number> {
    return repositories().customer.countActive(branchFilter);
  }

  // Drafted lines count BEFORE the first write, or a refused line strands a seat.
  async createCustomer(
    data: CustomerInput,
    tenantId: string,
    limits: QuotaPair,
    active: QuotaPair,
    addingLines: number,
    actorRole: UserRole | null,
  ): Promise<Customer> {
    this.assertValidInput(data);
    billingService.assertQuotas(limits, active, {
      customers: active.customers + 1,
      plans: active.plans + addingLines,
    });
    const assigned = await this.assignmentOf(data, tenantId, actorRole, null);
    const row = await repositories().customer.create(
      newCustomerPayload({ ...data, assignedUserId: assigned.userId }, tenantId),
    );
    return mapDbCustomerToCustomer(row);
  }

  async updateCustomer(
    previous: Customer,
    data: CustomerInput,
    actorRole: UserRole | null,
  ): Promise<Customer> {
    this.assertValidInput(data);
    const assigned = await this.assignmentOf(data, previous.tenantId, actorRole, previous);
    const row = await repositories().customer.update(previous.id, {
      name: data.name.trim(),
      phone_number: data.phoneNumber?.trim() || null,
      address: data.address?.trim() || null,
      area: data.area?.trim() || null,
      notes: data.notes?.trim() || null,
      location_url: data.locationUrl?.trim() || null,
      branch_id: data.branchId,
      is_regular: data.isRegular,
      portal_password: portalPasswordOf(data),
      portal_enabled: data.portalEnabled,
      ...(assigned.changed ? { assigned_user_id: assigned.userId } : {}),
    });
    return mapDbCustomerToCustomer(row);
  }

  // Every customer must sit in the staff member's branch, or none is changed.
  async assignStaff(
    customers: readonly Customer[],
    userId: string | null,
    actorRole: UserRole | null,
  ): Promise<Customer[]> {
    if (!canAssignStaff(actorRole)) throw new Error(i18n.t("errors.assign_staff_admin_only"));
    if (customers.length === 0) return [];
    const staff = await this.staffById(userId);
    const pending: PendingAssignment = { userId, changed: true, needsCheck: userId !== null };
    for (const customer of customers) {
      const key = assigneeBlockKey(staff, pending, customer);
      if (key) throw new Error(i18n.t(key));
    }
    const rows = await repositories().customer.assignStaff(
      customers.map((c) => c.id),
      userId,
    );
    return rows.map(mapDbCustomerToCustomer);
  }

  private async assignmentOf(
    data: CustomerInput,
    tenantId: string,
    actorRole: UserRole | null,
    previous: Customer | null,
  ): Promise<PendingAssignment> {
    const pending = pendingAssignment({
      actorRole,
      pickedUserId: data.assignedUserId,
      tenantId,
      branchId: data.branchId,
      previous,
    });
    if (!pending.needsCheck) return pending;
    const key = assigneeBlockKey(await this.staffById(pending.userId), pending, {
      tenantId,
      branchId: data.branchId,
    });
    if (key) throw new Error(i18n.t(key));
    return pending;
  }

  private async staffById(userId: string | null): Promise<StaffFacts | undefined> {
    if (userId === null) return undefined;
    const staff = await userService.getUsers();
    return staff.find((s) => s.id === userId);
  }

  async deactivateCustomer(id: string): Promise<Customer> {
    const row = await repositories().customer.deactivate(id);
    return mapDbCustomerToCustomer(row);
  }

  async deleteCustomer(
    id: string,
  ): Promise<{ mode: "hard" } | { mode: "soft"; customer: Customer }> {
    const paymentCount = await repositories().customer.countPayments(id);
    if (paymentCount === 0) {
      await repositories().customer.delete(id);
      return { mode: "hard" };
    }
    const row = await repositories().customer.deactivate(id);
    return { mode: "soft", customer: mapDbCustomerToCustomer(row) };
  }

  async reactivateCustomer(id: string): Promise<Customer> {
    const row = await repositories().customer.reactivate(id);
    return mapDbCustomerToCustomer(row);
  }

  async deleteManyCustomers(
    ids: string[],
  ): Promise<{ hard: string[]; soft: string[] }> {
    if (ids.length === 0) return { hard: [], soft: [] };
    const withPayments = await repositories().customer.customersWithPayments(ids);
    const soft = ids.filter((id) => withPayments.has(id));
    const hard = ids.filter((id) => !withPayments.has(id));
    await Promise.all([
      repositories().customer.deactivateMany(soft),
      repositories().customer.deleteMany(hard),
    ]);
    return { hard, soft };
  }

  assertValidInput(data: CustomerInput): void {
    if (!data.name.trim())
      throw new Error(i18n.t("errors.customer_name_required"));
    if (!data.branchId) {
      throw new Error(i18n.t("errors.customer_needs_branch"));
    }
    if (
      data.portalEnabled &&
      (data.portalPassword ?? "").trim().length < MIN_PORTAL_PASSWORD_LENGTH
    ) {
      throw new Error(
        i18n.t("errors.portal_password_too_short", {
          count: MIN_PORTAL_PASSWORD_LENGTH,
        }),
      );
    }
  }
}

// Switching the portal off CLEARS the password — a stale one is unguarded.
function portalPasswordOf(data: CustomerInput): string | null {
  if (!data.portalEnabled) return null;
  return data.portalPassword?.trim() || null;
}

// The one shape a new customer row takes; the form and the import both write it.
export function newCustomerPayload(data: CustomerInput, tenantId: string): CreateCustomerPayload {
  return {
    name: data.name.trim(),
    phone_number: data.phoneNumber?.trim() || null,
    address: data.address?.trim() || null,
    area: data.area?.trim() || null,
    notes: data.notes?.trim() || null,
    location_url: data.locationUrl?.trim() || null,
    branch_id: data.branchId,
    tenant_id: tenantId,
    active: true,
    is_regular: data.isRegular,
    cancelled_at: null,
    portal_password: portalPasswordOf(data),
    portal_enabled: data.portalEnabled,
    assigned_user_id: data.assignedUserId,
  };
}

export default new CustomerService();
