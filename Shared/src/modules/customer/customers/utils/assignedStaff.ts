import type { TFunction } from "i18next";
import type { AppUser, Customer, UserRole } from "@shared/core/types";

export type StaffFacts = Pick<AppUser, "id" | "fullName" | "active" | "tenantId" | "branchId">;

export interface AssignmentRequest {
  actorRole: UserRole | null;
  pickedUserId: string | null;
  tenantId: string;
  branchId: string | null;
  previous: Pick<Customer, "assignedUserId" | "branchId"> | null;
}

export interface PendingAssignment {
  userId: string | null;
  changed: boolean;
  needsCheck: boolean;
}

export function canAssignStaff(role: UserRole | null | undefined): boolean {
  return role === "admin" || role === "superadmin";
}

// Tenant-wide staff (branch NULL) belong to every branch.
export function staffServesBranch(staff: Pick<AppUser, "branchId">, branchId: string | null): boolean {
  return staff.branchId === null || staff.branchId === branchId;
}

export function assignableStaff<T extends StaffFacts>(staff: readonly T[], branchId: string | null): T[] {
  return assignableToAll(staff, [branchId]);
}

// One pick for many customers: only staff who serve every one of their branches.
export function assignableToAll<T extends StaffFacts>(
  staff: readonly T[],
  branchIds: readonly (string | null)[],
): T[] {
  return staff
    .filter((s) => s.active && branchIds.every((branchId) => staffServesBranch(s, branchId)))
    .sort((a, b) => a.fullName.localeCompare(b.fullName));
}

// A 'user' save keeps the stored assignee whatever it sent.
export function pendingAssignment(req: AssignmentRequest): PendingAssignment {
  const kept = req.previous?.assignedUserId ?? null;
  const userId = canAssignStaff(req.actorRole) ? req.pickedUserId : kept;
  const changed = userId !== kept;
  const moved = req.previous !== null && req.previous.branchId !== req.branchId;
  return { userId, changed, needsCheck: userId !== null && (changed || moved) };
}

// An unchanged pick may be inactive (the link stays); a new one may not.
export function assigneeBlockKey(
  staff: StaffFacts | undefined,
  pending: PendingAssignment,
  customer: { tenantId: string; branchId: string | null },
): string | null {
  if (!pending.needsCheck) return null;
  if (!staff || staff.tenantId !== customer.tenantId) return "errors.assignee_not_found";
  if (pending.changed && !staff.active) return "errors.assignee_inactive";
  return staffServesBranch(staff, customer.branchId) ? null : "errors.assignee_other_branch";
}

export interface AssignedStaff {
  name: string;
  inactive: boolean;
}

export function assignedStaffOf(
  staff: readonly Pick<AppUser, "id" | "fullName" | "active">[],
  userId: string | null,
): AssignedStaff | null {
  if (userId === null) return null;
  const found = staff.find((s) => s.id === userId);
  return found ? { name: found.fullName, inactive: !found.active } : null;
}

export function assignedStaffText(staff: AssignedStaff, t: TFunction): string {
  return staff.inactive ? t("customers.assigned_inactive", { name: staff.name }) : staff.name;
}
