/** @type {import('tailwindcss').Config} */
module.exports = {
  content: ["./app/**/*.{js,jsx,ts,tsx}", "./src/**/*.{js,jsx,ts,tsx}"],
  presets: [require("nativewind/preset")],
  darkMode: "class",
  theme: {
    extend: {
      colors: {
        ink: "#14161f",
        canvas: "#ffffff",
        hairline: "#eceef3",
        primary: {
          DEFAULT: "#2f36a8",
          container: "#e6e8fb",
          "on-container": "#1e2480",
        },
        gray: {
          50: "#f4f5f8",
          100: "#eef0f5",
          200: "#e5e7ef",
          300: "#d0d3df",
          400: "#9a9eb0",
          500: "#6c7083",
          600: "#4d5164",
          700: "#363a4b",
          800: "#232635",
          900: "#14161f",
        },
        success: "#0b8553",
        "success-light": "#e9f8f1",
        danger: "#d92d43",
        warning: "#d97f06",
        "warning-light": "#fff7e8",
      },
    },
  },
  plugins: [],
};
