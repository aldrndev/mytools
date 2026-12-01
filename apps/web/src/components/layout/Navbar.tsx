import { Link } from '@tanstack/react-router';
import { FileEdit, FileText, History, Layers3, Receipt, ReceiptText } from 'lucide-react';

const destinations = [
  { to: '/pdf-editor', label: 'Bank Statement', icon: FileEdit, accent: 'blue' },
  { to: '/salary-slip', label: 'Slip gaji', icon: Receipt, accent: 'mint' },
  { to: '/spt-tahunan', label: 'SPT Tahunan', icon: FileText, accent: 'blue' },
  { to: '/bukti-potong-a1', label: 'Bukti Potong A1', icon: ReceiptText, accent: 'blue' },
  { to: '/salary-slip/history', label: 'Riwayat', icon: History, accent: 'mint' },
] as const;

export function Navbar() {
  return (
    <header className="shell-header">
      <div className="shell-nav liquid-glass">
        <Link to="/" className="shell-brand" aria-label="DigiTools, beranda">
          <span className="brand-icon">
            <Layers3 size={20} aria-hidden="true" />
          </span>
          DigiTools
        </Link>
        <nav aria-label="Navigasi utama" className="shell-links">
          {destinations.map(({ to, label, icon: Icon, accent }) => (
            <Link
              key={to}
              to={to}
              activeOptions={{ exact: true, includeSearch: false }}
              className="shell-link"
              data-accent={accent}
            >
              <Icon size={17} aria-hidden="true" />
              {label}
            </Link>
          ))}
        </nav>
      </div>
    </header>
  );
}
