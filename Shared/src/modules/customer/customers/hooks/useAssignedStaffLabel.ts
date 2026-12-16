import { useEffect } from "react";
import { useTranslation } from "react-i18next";
import {
  assignedStaffOf,
  assignedStaffText,
} from "@shared/modules/customer/customers/utils/assignedStaff";
import { useUserSlice } from "@shared/state/hooks/useUserSlice";

// Null when nobody is assigned or the staff member is outside the loaded list.
export function useAssignedStaffLabel(): (userId: string | null) => string | null {
  const { t } = useTranslation();
  const users = useUserSlice((s) => s.items);
  const getUsers = useUserSlice((s) => s.getUsers);

  useEffect(() => {
    void getUsers();
  }, [getUsers]);

  return (userId) => {
    const staff = assignedStaffOf(users, userId);
    return staff ? assignedStaffText(staff, t) : null;
  };
}
