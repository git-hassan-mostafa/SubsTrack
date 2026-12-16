import { useTranslation } from "react-i18next";
import { Dropdown, type DropdownOption } from "@/src/shared/components/Dropdown";
import type { CustomerFormStaff } from "@shared/modules/customer/customers/hooks/useCustomerForm";
import { assignedStaffText } from "@shared/modules/customer/customers/utils/assignedStaff";

interface Props {
  staff: CustomerFormStaff;
  value: string | null;
  onChange: (userId: string | null) => void;
}

// Staff (role user) see the name but cannot change it.
export function AssignedStaffField({ staff, value, onChange }: Props) {
  const { t } = useTranslation();
  const options: DropdownOption<string>[] = staff.canAssign
    ? staff.choices.map((user) => ({
        value: user.id,
        label: assignedStaffText({ name: user.fullName, inactive: !user.active }, t),
      }))
    : value && staff.current
      ? [{ value, label: assignedStaffText(staff.current, t) }]
      : [];

  return (
    <Dropdown
      label={t("customers.assigned_staff")}
      placeholder={t("customers.not_assigned")}
      options={options}
      value={value}
      onChange={onChange}
      nullable
      nullLabel={t("customers.not_assigned")}
      nullSublabel={t("customers.assigned_staff_hint")}
      disabled={!staff.canAssign}
      disabledHint={t("errors.assign_staff_admin_only")}
      searchable
    />
  );
}
