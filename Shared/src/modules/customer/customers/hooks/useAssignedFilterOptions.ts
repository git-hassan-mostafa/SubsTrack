import { useEffect } from "react";
import { useTranslation } from "react-i18next";
import { assignedStaffText } from "@shared/modules/customer/customers/utils/assignedStaff";
import { assignedFilterOptions } from "@shared/modules/customer/customers/utils/customerFilters";
import { useUserSlice } from "@shared/state/hooks/useUserSlice";

// Inactive staff stay listed: their customers keep the link.
export function useAssignedFilterOptions(): { value: string; label: string }[] {
  const { t } = useTranslation();
  const users = useUserSlice((s) => s.items);
  const getUsers = useUserSlice((s) => s.getUsers);

  useEffect(() => {
    void getUsers();
  }, [getUsers]);

  const byName = [...users].sort((a, b) => a.fullName.localeCompare(b.fullName));
  return assignedFilterOptions(
    byName,
    { me: t("customers.filters.assigned_me"), none: t("customers.filters.assigned_none") },
    (user) => assignedStaffText({ name: user.fullName, inactive: !user.active }, t),
  );
}
