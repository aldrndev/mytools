import { FileText, PenLine } from 'lucide-react';

export function DocumentArtwork() {
  return (
    <div className="document-art" aria-hidden="true">
      <div className="document-art__halo" />
      <div className="document-art__back" />
      <div className="document-art__sheet">
        <FileText className="document-art__icon" />
        <div className="document-art__lines">
          <i />
          <i />
          <i />
        </div>
      </div>
      <span className="document-art__pen">
        <PenLine />
      </span>
    </div>
  );
}
