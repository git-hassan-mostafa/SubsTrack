import { useEffect, useState } from "react";
import type { AppUser, Customer } from "@shared/core/types";
import { useActiveBranches } from "@shared/modules/admin/branches/hooks/useActiveBranches";
import { newCustomerBranchId } from "@shared/modules/admin/branches/utils/defaultBranch";
import { useAuth } from "@shared/modules/authentication/auth/hooks/useAuth";
import {
  useLineDrafts,
  type RemoveLineChoiceView,
  type LineDrafts,
} from "@shared/modules/customer/customer-plans/hooks/useLineDrafts";
import type { CustomerInput } from "@shared/modules/customer/customers/services/CustomerService";
import {
  assignableStaff,
  assignedStaffOf,
  canAssignStaff,
  type AssignedStaff,
} from "@shared/modules/customer/customers/utils/assignedStaff";
import { useDirtyForm } from "@shared/shared/hooks/useDirtyForm";
import { useUiPrefStore } from "@shared/shared/lib/uiPrefStore";
import { useCustomerPlanSlice } from "@shared/state/hooks/useCustomerPlanSlice";
import { useCustomerSlice } from "@shared/state/hooks/useCustomerSlice";
import { usePlanSlice } from "@shared/state/hooks/usePlanSlice";
import { useUserSlice } from "@shared/state/hooks/useUserSlice";

export type CustomerFormFields = {
  name: string;
  phoneNumber: string;
  address: string;
  area: string;
  notes: string;
  locationUrl: string;
  branchId: string | null;
  isRegular: boolean;
  portalEnabled: boolean;
  portalPassword: string;
  assignedUserId: string | null;
};

export interface CustomerFormStaff {
  canAssign: boolean;
  choices: AppUser[];
  current: AssignedStaff | null;
}

export interface CustomerForm {
  form: CustomerFormFields;
  change: (patch: Partial<CustomerFormFields>) => void;
  lines: LineDrafts;
  staff: CustomerFormStaff;
  dirty: boolean;
  canSubmit: boolean;
  submitting: boolean;
  error: string | null;
  clearError: () => void;
  submit: () => Promise<Customer | null>;
}

function fieldsOf(customer: Customer | null, branchId: string | null): CustomerFormFields {
  return {
    name: customer?.name ?? "",
    phoneNumber: customer?.phoneNumber ?? "",
    address: customer?.address ?? "",
    area: customer?.area ?? "",
    notes: customer?.notes ?? "",
    locationUrl: customer?.locationUrl ?? "",
    branchId,
    isRegular: customer?.isRegular ?? true,
    portalEnabled: customer?.portalEnabled ?? false,
    portalPassword: customer?.portalPassword ?? "",
    assignedUserId: customer?.assignedUserId ?? null,
  };
}

// Another branch has other staff, so moving the customer drops an admin's pick.
function pickClearedBy(
  prev: CustomerFormFields,
  patch: Partial<CustomerFormFields>,
  canAssign: boolean,
): Partial<CustomerFormFields> {
  const moved = patch.branchId !== undefined && patch.branchId !== prev.branchId;
  return moved && canAssign ? { assignedUserId: null } : {};
}

// The stored assignee stays pickable while unchanged, even once inactive.
function staffOf(
  users: AppUser[],
  form: CustomerFormFields,
  customer: Customer | null,
  canAssign: boolean,
): CustomerFormStaff {
  const choices = assignableStaff(users, form.branchId);
  const stored = users.find((u) => u.id === customer?.assignedUserId);
  const keepStored =
    stored !== undefined &&
    stored.id === form.assignedUserId &&
    !choices.some((u) => u.id === stored.id);
  return {
    canAssign,
    choices: keepStored ? [...choices, stored] : choices,
    current: assignedStaffOf(users, form.assignedUserId),
  };
}

function inputOf(form: CustomerFormFields): CustomerInput {
  return {
    name: form.name,
    phoneNumber: form.phoneNumber || null,
    address: form.address || null,
    area: form.area || null,
    notes: form.notes || null,
    locationUrl: form.locationUrl || null,
    branchId: form.branchId,
    isRegular: form.isRegular,
    portalEnabled: form.portalEnabled,
    portalPassword: form.portalPassword || null,
    assignedUserId: form.assignedUserId,
  };
}

// Row first, then lines; a retry after a refused line edits, never re-creates.
export function useCustomerForm(
  customer: Customer | null,
  removeChoice: RemoveLineChoiceView,
): CustomerForm {
  const { user } = useAuth();
  const activeBranches = useActiveBranches();
  const currentBranchId = useUiPrefStore((s) => s.currentBranchId);
  const createCustomer = useCustomerSlice((s) => s.createCustomer);
  const updateCustomer = useCustomerSlice((s) => s.updateCustomer);
  const customerError = useCustomerSlice((s) => s.error);
  const clearCustomerError = useCustomerSlice((s) => s.clearError);
  const syncLines = useCustomerPlanSlice((s) => s.syncLines);
  const planError = useCustomerPlanSlice((s) => s.error);
  const clearPlanError = useCustomerPlanSlice((s) => s.clearError);
  const getPlans = usePlanSlice((s) => s.getPlans);
  const users = useUserSlice((s) => s.items);
  const getUsers = useUserSlice((s) => s.getUsers);
  const [form, setForm] = useState<CustomerFormFields>(() =>
    fieldsOf(
      customer,
      customer ? customer.branchId : newCustomerBranchId(user, activeBranches, currentBranchId),
    ),
  );
  const [submitting, setSubmitting] = useState(false);
  const [created, setCreated] = useState<Customer | null>(null);
  const canAssign = canAssignStaff(user?.role);
  const lines = useLineDrafts({ customer, branchId: form.branchId, removeChoice });
  const formDirty = useDirtyForm(form);

  useEffect(() => {
    clearCustomerError();
    clearPlanError();
    void getPlans();
    void getUsers();
    return () => {
      clearCustomerError();
      clearPlanError();
    };
  }, [clearCustomerError, clearPlanError, getPlans, getUsers]);

  const clearError = () => {
    clearCustomerError();
    clearPlanError();
  };

  const change = (patch: Partial<CustomerFormFields>) => {
    setForm((prev) => ({ ...prev, ...patch, ...pickClearedBy(prev, patch, canAssign) }));
    if (customerError || planError) clearError();
  };

  const submit = async (): Promise<Customer | null> => {
    if (!user || submitting) return null;
    setSubmitting(true);
    try {
      const drafted = lines.result();
      const target = customer ?? created;
      const saved = target
        ? await updateCustomer(target, inputOf(form))
        : await createCustomer(inputOf(form), user.tenantId, drafted.lines.length);
      if (!saved) return null;
      if (!target) setCreated(saved);
      const synced = await syncLines(
        target ?? saved,
        drafted.lines,
        customer ? drafted.removed : [],
        customer ? drafted.reactivated : [],
        user.tenantId,
      );
      return synced ? saved : null;
    } finally {
      setSubmitting(false);
    }
  };

  const staff = staffOf(users, form, customer, canAssign);

  return {
    form,
    change,
    lines,
    staff,
    dirty: formDirty || lines.dirty,
    canSubmit: form.name.trim() !== "" && form.branchId !== null,
    submitting,
    error: customerError ?? planError,
    clearError,
    submit,
  };
}
