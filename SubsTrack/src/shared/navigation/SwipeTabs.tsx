import type { ReactNode } from "react";
import { StyleSheet, View } from "react-native";
import { useSafeAreaInsets } from "react-native-safe-area-context";
import { withLayoutContext } from "expo-router";
import type { BottomTabBarProps } from "expo-router/js-tabs";
import {
  CommonActions,
  TabRouter,
  useNavigationBuilder,
  type DefaultNavigatorOptions,
  type NavigationProp,
  type ParamListBase,
  type TabNavigationState,
  type TabRouterOptions,
} from "expo-router/react-navigation";
import { SwipePager } from "@/src/shared/components/pager/SwipePager";

export type SwipeTabBarProps = Pick<
  BottomTabBarProps,
  "state" | "navigation" | "insets"
>;

type TabState = TabNavigationState<ParamListBase>;

type SwipeTabOptions = { title?: string };

type SwipeTabEvents = {
  tabPress: { data: undefined; canPreventDefault: true };
  tabLongPress: { data: undefined };
};

type Props = DefaultNavigatorOptions<
  ParamListBase,
  string | undefined,
  TabState,
  SwipeTabOptions,
  SwipeTabEvents,
  NavigationProp<ParamListBase>
> &
  TabRouterOptions & {
    visibleTabs: string[];
    tabBar: (props: SwipeTabBarProps) => ReactNode;
  };

const styles = StyleSheet.create({ fill: { flex: 1 } });

function isAtRoot(route: TabState["routes"][number]): boolean {
  const inner = route.state;
  if (!inner) return true;
  return (inner.index ?? inner.routes.length - 1) === 0;
}

// hidden tabs stay registered, and still show when they hold the focus (#93)
function SwipeTabNavigator({ visibleTabs, tabBar, ...options }: Props) {
  const insets = useSafeAreaInsets();
  const { state, descriptors, navigation, NavigationContent } =
    useNavigationBuilder<
      TabState,
      TabRouterOptions,
      Record<string, () => void>,
      SwipeTabOptions,
      SwipeTabEvents
    >(TabRouter, options);

  const focused = state.routes[state.index];
  const pages = state.routes.filter(
    (route) => visibleTabs.includes(route.name) || route.key === focused.key,
  );

  const openPage = (at: number) =>
    navigation.dispatch({
      ...CommonActions.navigate(pages[at]),
      target: state.key,
    });

  return (
    <NavigationContent>
      <View style={styles.fill}>
        <SwipePager
          keepMounted
          enabled={visibleTabs.includes(focused.name) && isAtRoot(focused)}
          pages={pages.map((route) => route.key)}
          index={pages.findIndex((route) => route.key === focused.key)}
          onIndexChange={openPage}
          renderPage={(key) => descriptors[key].render()}
        />
        {tabBar({
          state,
          insets,
          navigation: navigation as unknown as SwipeTabBarProps["navigation"],
        })}
      </View>
    </NavigationContent>
  );
}

export const SwipeTabs = withLayoutContext<
  SwipeTabOptions,
  typeof SwipeTabNavigator,
  TabState,
  SwipeTabEvents
>(SwipeTabNavigator);
