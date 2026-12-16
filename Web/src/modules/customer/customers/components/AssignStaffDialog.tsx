import { useTranslation } from "react-i18next";
import type { Customer } from "@shared/core/types";
import { useAssignStaff } from "@shared/modules/customer/customers/hooks/useAssignStaff";
import { FormDialog } from "@/shared/components/FormDialog";
import { SearchableSelect } from "@/shared/components/SearchableSelect";

interface AssignStaffDialogProps {
  customers: Customer[];
  onClose: () => void;
  onAssigned: (customers: Customer[]) => void;
}

export function AssignStaffDialog({ customers, onClose, onAssigned }: AssignStaffDialogProps) {
  const { t } = useTranslation();
  const assign = useAssignStaff(customers);

  const save = async () => {
    const saved = await assign.submit();
    if (saved) onAssigned(saved);
  };

  return (
    <FormDialog
      open
      title={t("customers.assign_staff")}
      subtitle={t("common.selected_count", { count: customers.length })}
      onClose={onClose}
      onSubmit={save}
      error={assign.error}
      onDismissError={assign.clearError}
      submitLabel={t("common.save_changes")}
      submitDisabled={assign.submitting}
    >
      <SearchableSelect<string>
        label={t("customers.assigned_staff")}
        value={assign.userId}
        onChange={assign.setUserId}
        options={assign.choices.map((user) => ({ value: user.id, label: user.fullName }))}
        nullOption={{ label: t("customers.not_assigned") }}
        helperText={t("customers.assign_staff_hint")}
        fullWidth
      />
    </FormDialog>
  );
}
