import { Stack } from "expo-router";
import { STACK_OPTIONS } from "@/src/shared/navigation/stackOptions";

// Keeps `index` under a deep-linked/refreshed nested page — see the customers layout.
export const unstable_settings = { anchor: "index" };

export default function TransactionsLayout() {
  return <Stack screenOptions={STACK_OPTIONS} />;
}
