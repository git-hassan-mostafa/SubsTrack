import type { ReactNode } from "react";
import { useLanguageStore } from "@/src/core/i18n/languageStore";

export type FontWeightName = "Regular" | "Medium" | "SemiBold" | "Bold";

const ARABIC_LETTERS = /[\u0600-\u06FF\u0750-\u077F\uFB50-\uFDFF\uFE70-\uFEFF]/;

function hasArabic(children: ReactNode): boolean {
  if (typeof children === "string") return ARABIC_LETTERS.test(children);
  return Array.isArray(children) && children.some(hasArabic);
}

// Inter has no Arabic letters, so an Arabic name in the English app takes Cairo
export function fontFamilyFor(
  weight: FontWeightName = "Regular",
  children?: ReactNode,
): string {
  const arabic =
    useLanguageStore.getState().language === "ar" || hasArabic(children);
  if (!arabic) return `Inter-${weight}`;
  return weight === "Regular" ? "Cairo" : `Cairo-${weight}`;
}
