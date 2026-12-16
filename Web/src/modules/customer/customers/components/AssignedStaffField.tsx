import { useTranslation } from "react-i18next";
import type { CustomerFormStaff } from "@shared/modules/customer/customers/hooks/useCustomerForm";
import { assignedStaffText } from "@shared/modules/customer/customers/utils/assignedStaff";
import { SearchableSelect, type SelectOption } from "@/shared/components/SearchableSelect";

interface AssignedStaffFieldProps {
  staff: CustomerFormStaff;
  value: string | null;
  onChange: (userId: string | null) => void;
}

// Staff (role user) see the name but cannot change it.
export function AssignedStaffField({ staff, value, onChange }: AssignedStaffFieldProps) {
  const { t } = useTranslation();
  const options: SelectOption<string>[] = staff.canAssign
    ? staff.choices.map((user) => ({
        value: user.id,
        label: assignedStaffText({ name: user.fullName, inactive: !user.active }, t),
      }))
    : value && staff.current
      ? [{ value, label: assignedStaffText(staff.current, t) }]
      : [];

  return (
    <SearchableSelect<string>
      label={t("customers.assigned_staff")}
      value={value}
      onChange={onChange}
      options={options}
      nullOption={{ label: t("customers.not_assigned") }}
      helperText={staff.canAssign ? t("customers.assigned_staff_hint") : t("errors.assign_staff_admin_only")}
      disabled={!staff.canAssign}
      fullWidth
    />
  );
}
