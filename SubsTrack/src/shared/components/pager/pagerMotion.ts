import { I18nManager } from "react-native";

const ACTIVATE_AT = 14;
const REFUSE_AT = 10;
const NEVER = 100000;
const TURN_DISTANCE = 0.4;
const TURN_SPEED = 0.8;

// next page sits on the right in English, on the left in Arabic
export const READING_DIRECTION = I18nManager.isRTL ? -1 : 1;

// a swipe towards a missing page fails early, so an outer pager can take it
export function swipeOffsets(canPrev: boolean, canNext: boolean) {
  const canGoLeft = READING_DIRECTION > 0 ? canNext : canPrev;
  const canGoRight = READING_DIRECTION > 0 ? canPrev : canNext;
  const activeOffsetX: [number, number] = [
    canGoLeft ? -ACTIVATE_AT : -NEVER,
    canGoRight ? ACTIVATE_AT : NEVER,
  ];
  const failOffsetX: [number, number] = [
    canGoLeft ? -NEVER : -REFUSE_AT,
    canGoRight ? NEVER : REFUSE_AT,
  ];
  const failOffsetY: [number, number] = [-ACTIVATE_AT, ACTIVATE_AT];
  return { activeOffsetX, failOffsetX, failOffsetY };
}

// both in page widths, positive = towards the page being opened
export function shouldTurn(distance: number, speed: number): boolean {
  "worklet";
  if (speed <= -TURN_SPEED) return false;
  return distance >= TURN_DISTANCE || speed >= TURN_SPEED;
}
