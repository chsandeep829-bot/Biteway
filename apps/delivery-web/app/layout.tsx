import type { ReactNode } from "react";
export const metadata = { title: "Biteway Delivery", description: "Biteway delivery partner workspace" };
export default function RootLayout({ children }: { children: ReactNode }) {
  return <html lang="en"><body style={{ margin: 0 }}>{children}</body></html>;
}
