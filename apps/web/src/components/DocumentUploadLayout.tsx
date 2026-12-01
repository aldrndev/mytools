import type { ReactNode } from 'react';
import { DocumentArtwork } from '@/components/DocumentArtwork';

export function DocumentUploadLayout({
  title,
  description,
  children,
}: {
  title: string;
  description: string;
  children: ReactNode;
}) {
  return (
    <section className="workspace-frame py-8 sm:py-14">
      <header className="tool-heading">
        <h1>{title}</h1>
        <p className="mt-3 max-w-lg leading-relaxed text-dark-200">{description}</p>
      </header>
      <div className="glass-card grid items-center gap-4 p-4 sm:p-7 md:grid-cols-[0.75fr_1.25fr]">
        <div className="mx-auto w-40 sm:w-52 md:w-full">
          <DocumentArtwork />
        </div>
        <div className="min-w-0">{children}</div>
      </div>
    </section>
  );
}
