import type { ReactNode } from 'react';
export const metadata = { title: 'Biteway Partner', description: 'Biteway restaurant partner portal' };
export default function RootLayout({ children }: { children: ReactNode }) {
  return <html lang="en"><body style={{margin:0}}>{children}</body></html>;
}
