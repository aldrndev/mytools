import { LockKeyhole } from 'lucide-react';

export function Footer() {
  return (
    <footer className="shell-footer">
      <span className="inline-flex items-center gap-2">
        <LockKeyhole size={15} aria-hidden="true" />
        Pemrosesan di perangkat
      </span>
    </footer>
  );
}
