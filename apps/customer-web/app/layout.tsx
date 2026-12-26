import type { Metadata } from 'next';
import './globals.css';

export const metadata: Metadata = {
  title: 'Biteway | Your food. Your way.',
  description: 'Discover restaurants and order your favourite food with Biteway.',
};

export default function RootLayout({ children }: Readonly<{ children: React.ReactNode }>) {
  return <html lang="en"><body>{children}</body></html>;
}
