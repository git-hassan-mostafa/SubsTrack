import { configurePhone } from "@/src/platform/configurePhone";
import { useAuthSlice } from "@shared/state/hooks/useAuthSlice";
import { initI18n } from "@/src/core/i18n/setup";
import { useOptionSlice } from "@shared/state/hooks/useOptionSlice";
import { resetAllDomainStores } from "@shared/shared/lib/storeReset";
import { CrashGate } from "@/src/shared/components/CrashGate";
import { LoadingScreen } from "@/src/shared/components/LoadingScreen";
import { UpdateRequiredScreen } from "@/src/shared/components/UpdateRequiredScreen";
import { useSyncStatus } from "@/src/shared/hooks/useSyncStatus";
import { Slot, useRouter, useSegments } from "expo-router";
import { StatusBar } from "expo-status-bar";
import * as Font from "expo-font";
import { useEffect, useState } from "react";
import { GestureHandlerRootView } from "react-native-gesture-handler";
import { KeyboardProvider } from "react-native-keyboard-controller";
import "../global.css";
import { enableMapSet } from "immer";
import { initOffline } from "@/src/core/offline";
import { refreshActiveData } from "@shared/state/refreshActiveData";
import { installGlobalErrorHandler } from "@/src/core/errorLog/globalHandler";
import { startSync } from "@/src/core/offline/sync";

configurePhone();

export default function RootLayout() {
  const [i18nReady, setI18nReady] = useState(false);
  const [fontsLoaded, fontsError] = Font.useFonts({
    "Inter-Regular": require("../assets/fonts/Inter-Regular.ttf"),
    "Inter-Medium": require("../assets/fonts/Inter-Medium.ttf"),
    "Inter-SemiBold": require("../assets/fonts/Inter-SemiBold.ttf"),
    "Inter-Bold": require("../assets/fonts/Inter-Bold.ttf"),
    Cairo: require("../assets/fonts/Cairo-Regular.ttf"),
    "Cairo-Medium": require("../assets/fonts/Cairo-Medium.ttf"),
    "Cairo-SemiBold": require("../assets/fonts/Cairo-SemiBold.ttf"),
    "Cairo-Bold": require("../assets/fonts/Cairo-Bold.ttf"),
  });
  const fontsReady = fontsLoaded || !!fontsError;

  const user = useAuthSlice((s) => s.user);
  const loading = useAuthSlice((s) => s.loading);
  const restoreSession = useAuthSlice((s) => s.restoreSession);
  const fetchOptions = useOptionSlice((s) => s.fetchOptions);
  const { outdated } = useSyncStatus();
  const segments = useSegments();
  const router = useRouter();

  useEffect(() => {
    enableMapSet();
    installGlobalErrorHandler();
    (async () => {
      await initOffline();
      startSync(refreshActiveData);
      fetchOptions();
      try {
        await initI18n();
        setI18nReady(true);
        restoreSession();
      } catch (error) {
        console.error("[RootLayout] Failed to initialize i18n:", error);
      }
    })();
  }, [fetchOptions, restoreSession]);

  useEffect(() => {
    if (!i18nReady || loading) return;
    const inAuth = segments[0] === "(auth)";
    const inPublic = (segments[0] as string) === "(public)";
    if (inPublic) return;
    if (!user && !inAuth) {
      resetAllDomainStores();
      router.replace("/(auth)/login");
    } else if (user && inAuth) {
      const isAdmin = user.role === "admin" || user.role === "superadmin";
      router.replace(
        isAdmin ? "/(app)/(tabs)/home" : "/(app)/(tabs)/customers",
      );
    }
  }, [user, loading, segments, router, i18nReady]);

  if (!i18nReady || loading || !fontsReady) return <LoadingScreen />;

  return (
    <GestureHandlerRootView style={{ flex: 1 }}>
      <KeyboardProvider>
        <CrashGate>
          <StatusBar style="dark" />
          <Slot />
          {outdated ? <UpdateRequiredScreen /> : null}
        </CrashGate>
      </KeyboardProvider>
    </GestureHandlerRootView>
  );
}
