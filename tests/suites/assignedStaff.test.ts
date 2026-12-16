import type { AppUser } from "@shared/core/types";
import customerService from "@shared/modules/customer/customers/services/CustomerService";
import {
  assignableStaff,
  assignableToAll,
  assignedStaffOf,
  assigneeBlockKey,
  canAssignStaff,
  pendingAssignment,
  type AssignmentRequest,
} from "@shared/modules/customer/customers/utils/assignedStaff";
import {
  ASSIGNED_TO_ME,
  DEFAULT_CUSTOMER_FILTERS,
  isCustomerFilterQuery,
  matchesCustomerFilters,
  NOT_ASSIGNED,
  toCustomerFilterQuery,
  type CustomerListFacts,
} from "@shared/modules/customer/customers/utils/customerFilters";
import {
  readCustomerStatusFacts,
  type CustomerStatusFactsWire,
} from "@shared/modules/customer/customers/utils/customerStatusFacts";
import { customer } from "../helpers/factories";

const NORTH = "b-north";
const SOUTH = "b-south";
const SAMI = "0b9f8a4e-8a3c-4c1e-9d5f-2f6b8a1c0d3e";
const RANA = "1c8e7b3d-7b2b-4b0d-8c4e-1e5a7b0c9d2f";

function staff(over: Partial<AppUser> = {}): AppUser {
  return {
    id: SAMI,
    username: "sami",
    fullName: "Sami",
    phoneNumber: null,
    role: "user",
    active: true,
    tenantId: "t1",
    branchId: NORTH,
    createdAt: "2026-01-01T00:00:00.000Z",
    ...over,
  };
}

const request = (over: Partial<AssignmentRequest> = {}): AssignmentRequest => ({
  actorRole: "admin",
  pickedUserId: SAMI,
  tenantId: "t1",
  branchId: NORTH,
  previous: null,
  ...over,
});

const blockOf = (who: AppUser | undefined, req: AssignmentRequest) =>
  assigneeBlockKey(who, pendingAssignment(req), { tenantId: req.tenantId, branchId: req.branchId });

describe("TC-SA-01..08 — who may assign, and whom", () => {
  it("TC-SA-01 only admins and the owner set the assigned staff", () => {
    expect(canAssignStaff("admin")).toBe(true);
    expect(canAssignStaff("superadmin")).toBe(true);
    expect(canAssignStaff("user")).toBe(false);
    expect(canAssignStaff(null)).toBe(false);
  });

  it("TC-SA-02 a staff save ignores the pick: a new customer gets nobody, an edit keeps the old one", () => {
    expect(pendingAssignment(request({ actorRole: "user" }))).toEqual({
      userId: null,
      changed: false,
      needsCheck: false,
    });
    const kept = pendingAssignment(
      request({ actorRole: "user", pickedUserId: null, previous: { assignedUserId: RANA, branchId: NORTH } }),
    );
    expect(kept).toEqual({ userId: RANA, changed: false, needsCheck: false });
  });

  it("TC-SA-03 an inactive staff member cannot be newly picked", () => {
    expect(blockOf(staff({ active: false }), request())).toBe("errors.assignee_inactive");
  });

  it("TC-SA-04 staff of another branch are refused; tenant-wide staff serve every branch", () => {
    expect(blockOf(staff({ branchId: SOUTH }), request())).toBe("errors.assignee_other_branch");
    expect(blockOf(staff({ branchId: null }), request())).toBeNull();
    expect(blockOf(staff(), request())).toBeNull();
  });

  it("TC-SA-05 someone unknown or from another organization is refused", () => {
    expect(blockOf(undefined, request())).toBe("errors.assignee_not_found");
    expect(blockOf(staff({ tenantId: "t2" }), request())).toBe("errors.assignee_not_found");
  });

  it("TC-SA-06 an unchanged pick stays even after the staff member is switched off", () => {
    const req = request({ previous: { assignedUserId: SAMI, branchId: NORTH } });
    expect(pendingAssignment(req).needsCheck).toBe(false);
    expect(blockOf(staff({ active: false }), req)).toBeNull();
  });

  it("TC-SA-07 moving the customer to a branch its staff member does not serve is refused", () => {
    const moved = request({ branchId: SOUTH, previous: { assignedUserId: SAMI, branchId: NORTH } });
    expect(blockOf(staff(), moved)).toBe("errors.assignee_other_branch");
    expect(blockOf(staff({ branchId: null }), moved)).toBeNull();
    expect(blockOf(staff({ active: false, branchId: null }), moved)).toBeNull();
  });

  it("TC-SA-08 clearing the pick is always allowed", () => {
    expect(blockOf(undefined, request({ pickedUserId: null, previous: { assignedUserId: SAMI, branchId: NORTH } }))).toBeNull();
  });

  it("TC-SA-09 bulk assign refuses a staff save before touching anything", async () => {
    await expect(customerService.assignStaff([customer()], SAMI, "user")).rejects.toThrow(
      "errors.assign_staff_admin_only",
    );
  });
});

describe("TC-SA-10..12 — the picker and the name shown", () => {
  const list = [
    staff({ id: "a", fullName: "Zeina", branchId: null }),
    staff({ id: "b", fullName: "Ali", branchId: NORTH }),
    staff({ id: "c", fullName: "Hadi", branchId: SOUTH }),
    staff({ id: "d", fullName: "Omar", branchId: NORTH, active: false }),
  ];

  it("TC-SA-10 the picker lists active staff of the branch plus tenant-wide staff, by name", () => {
    expect(assignableStaff(list, NORTH).map((s) => s.id)).toEqual(["b", "a"]);
  });

  it("TC-SA-11 a pick for many customers lists only staff serving every one of their branches", () => {
    expect(assignableToAll(list, [NORTH, SOUTH]).map((s) => s.id)).toEqual(["a"]);
    expect(assignableToAll(list, [NORTH, NORTH]).map((s) => s.id)).toEqual(["b", "a"]);
  });

  it("TC-SA-12 a switched-off staff member still shows, marked inactive", () => {
    expect(assignedStaffOf(list, "d")).toEqual({ name: "Omar", inactive: true });
    expect(assignedStaffOf(list, null)).toBeNull();
  });
});

describe("TC-SA-13..16 — the Assigned to filter", () => {
  const facts: CustomerListFacts = { status: null, debtUsd: 0, toCollectUsd: 0, lastPaidAt: null };
  const mine = customer({ id: "c1", assignedUserId: SAMI });
  const ranas = customer({ id: "c2", assignedUserId: RANA });
  const nobody = customer({ id: "c3", assignedUserId: null });
  const pick = (assignedTo: string | null, me: string | null = SAMI) =>
    toCustomerFilterQuery({ ...DEFAULT_CUSTOMER_FILTERS, assignedTo }, me);
  const shown = (assignedTo: string | null) =>
    [mine, ranas, nobody].filter((c) => matchesCustomerFilters(c, facts, pick(assignedTo))).map((c) => c.id);

  it("TC-SA-13 Anyone shows everybody, Not assigned only customers with nobody", () => {
    expect(shown(null)).toEqual(["c1", "c2", "c3"]);
    expect(shown(NOT_ASSIGNED)).toEqual(["c3"]);
  });

  it("TC-SA-14 Me is the signed-in user, sent to the server as their id", () => {
    expect(pick(ASSIGNED_TO_ME).assignedTo).toBe(SAMI);
    expect(shown(ASSIGNED_TO_ME)).toEqual(["c1"]);
    expect(shown(RANA)).toEqual(["c2"]);
  });

  it("TC-SA-15 the server accepts nobody / Not assigned / an id, and an older client that sends nothing", () => {
    const base = toCustomerFilterQuery(DEFAULT_CUSTOMER_FILTERS);
    expect(isCustomerFilterQuery({ ...base, assignedTo: NOT_ASSIGNED })).toBe(true);
    expect(isCustomerFilterQuery({ ...base, assignedTo: SAMI })).toBe(true);
    const { assignedTo: _dropped, ...older } = base;
    expect(isCustomerFilterQuery(older)).toBe(true);
    expect(isCustomerFilterQuery({ ...base, assignedTo: ASSIGNED_TO_ME })).toBe(false);
    expect(isCustomerFilterQuery({ ...base, assignedTo: "x' OR 1=1" })).toBe(false);
  });

  it("TC-SA-16 the server's facts carry each customer's assigned staff", () => {
    const wire: CustomerStatusFactsWire = {
      customers: [
        ["c1", "Ali", null, null, null, true, true, false, "2026-01-01", null, SAMI],
        ["c2", "Rana", null, null, null, true, true],
      ],
      lines: [],
      debts: [],
    };
    const read = readCustomerStatusFacts(wire, "month_start");
    expect(read.customers.map((c) => c.assignedUserId)).toEqual([SAMI, null]);
  });
});
