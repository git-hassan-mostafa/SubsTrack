import { Stack } from "expo-router";
import { STACK_OPTIONS } from "@/src/shared/navigation/stackOptions";

// keeps `index` under a deep-linked or refreshed nested page — see gotcha #82
export const unstable_settings = { anchor: "index" };

export default function CustomersLayout() {
  return <Stack screenOptions={STACK_OPTIONS} />;
}
