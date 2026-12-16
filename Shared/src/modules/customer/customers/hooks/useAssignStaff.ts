import { useEffect, useState } from "react";
import type { AppUser, Customer } from "@shared/core/types";
import { assignableToAll } from "@shared/modules/customer/customers/utils/assignedStaff";
import { useCustomerSlice } from "@shared/state/hooks/useCustomerSlice";
import { useUserSlice } from "@shared/state/hooks/useUserSlice";

export interface AssignStaffForm {
  choices: AppUser[];
  userId: string | null;
  setUserId: (userId: string | null) => void;
  submitting: boolean;
  error: string | null;
  clearError: () => void;
  submit: () => Promise<Customer[] | null>;
}

export function useAssignStaff(customers: readonly Customer[]): AssignStaffForm {
  const users = useUserSlice((s) => s.items);
  const getUsers = useUserSlice((s) => s.getUsers);
  const assignStaff = useCustomerSlice((s) => s.assignStaff);
  const error = useCustomerSlice((s) => s.error);
  const clearError = useCustomerSlice((s) => s.clearError);
  const [userId, setUserId] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  useEffect(() => {
    void getUsers();
    clearError();
    return () => clearError();
  }, [getUsers, clearError]);

  const submit = async (): Promise<Customer[] | null> => {
    if (submitting) return null;
    setSubmitting(true);
    try {
      return await assignStaff([...customers], userId);
    } finally {
      setSubmitting(false);
    }
  };

  return {
    choices: assignableToAll(
      users,
      customers.map((c) => c.branchId),
    ),
    userId,
    setUserId: (next) => {
      setUserId(next);
      if (error) clearError();
    },
    submitting,
    error,
    clearError,
    submit,
  };
}
