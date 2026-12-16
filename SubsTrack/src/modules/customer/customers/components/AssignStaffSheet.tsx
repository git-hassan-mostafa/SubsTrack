import { useTranslation } from "react-i18next";
import { FormSheet } from "@/src/shared/components/FormSheet";
import { Button } from "@/src/shared/components/Button";
import { Dropdown, type DropdownOption } from "@/src/shared/components/Dropdown";
import { ErrorBanner } from "@/src/shared/components/ErrorBanner";
import { Text } from "@/src/shared/components/Text";
import type { Customer } from "@shared/core/types";
import { useAssignStaff } from "@shared/modules/customer/customers/hooks/useAssignStaff";

interface Props {
  customers: Customer[];
  onDismiss: () => void;
  onAssigned: () => void;
}

export function AssignStaffSheet({ customers, onDismiss, onAssigned }: Props) {
  const { t } = useTranslation();
  const assign = useAssignStaff(customers);
  const options: DropdownOption<string>[] = assign.choices.map((user) => ({
    value: user.id,
    label: user.fullName,
  }));

  async function handleSubmit() {
    if (!(await assign.submit())) return;
    onAssigned();
    onDismiss();
  }

  return (
    <FormSheet
      onDismiss={onDismiss}
      title={t("customers.assign_staff")}
      subject={t("common.selected_count", { count: customers.length })}
    >
      {assign.error ? <ErrorBanner message={assign.error} onDismiss={assign.clearError} /> : null}
      <Dropdown
        label={t("customers.assigned_staff")}
        placeholder={t("customers.not_assigned")}
        options={options}
        value={assign.userId}
        onChange={assign.setUserId}
        nullable
        nullLabel={t("customers.not_assigned")}
        searchable
      />
      <Text className="text-xs text-gray-500 mb-4">{t("customers.assign_staff_hint")}</Text>
      <Button
        label={t("common.save_changes")}
        onPress={handleSubmit}
        loading={assign.submitting}
        fullWidth
      />
    </FormSheet>
  );
}
