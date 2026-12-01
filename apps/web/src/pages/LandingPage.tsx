import { Link } from '@tanstack/react-router';
import { ArrowUpRight, FileEdit, FileText, Receipt, ReceiptText } from 'lucide-react';
import { DocumentArtwork } from '@/components/DocumentArtwork';

const tools = [
  {
    to: '/pdf-editor',
    title: 'Bank Statement',
    description: 'Edit teks, transaksi, dan saldo di PDF rekening koran.',
    icon: FileEdit,
    accent: 'blue',
  },
  {
    to: '/salary-slip',
    title: 'Buat slip gaji',
    description: 'Siapkan slip PDF dengan perhitungan PPh 21 dan BPJS.',
    icon: Receipt,
    accent: 'mint',
  },
  {
    to: '/spt-tahunan',
    title: 'SPT Tahunan',
    description: 'Perbarui penghasilan dan PPh pada PDF SPT Coretax.',
    icon: FileText,
    accent: 'blue',
  },
  {
    to: '/bukti-potong-a1',
    title: 'Bukti Potong A1',
    description: 'Perbarui penghasilan dan PPh 21 pada PDF bukti potong.',
    icon: ReceiptText,
    accent: 'blue',
  },
] as const;

export function LandingPage() {
  return (
    <section className="workspace-frame landing">
      <div className="landing-hero">
        <div className="landing-copy">
          <h1>Ruang kerja dokumen</h1>
          <p>Ubah isi PDF atau siapkan slip gaji untuk karyawan.</p>
        </div>
        <DocumentArtwork />
      </div>
      <div className="grid gap-3 sm:grid-cols-2 sm:gap-5">
        {tools.map(({ to, title, description, icon: Icon, accent }) => (
          <Link key={to} to={to} className="tool-card" data-accent={accent}>
            <span className="tool-icon">
              <Icon size={24} aria-hidden="true" />
            </span>
            <div className="min-w-0 self-center">
              <h2>{title}</h2>
              <p>{description}</p>
            </div>
            <ArrowUpRight className="tool-arrow" size={20} aria-hidden="true" />
          </Link>
        ))}
      </div>
    </section>
  );
}
