import { type ReactNode, useId, useLayoutEffect, useRef } from 'react';

interface GlassDialogProps {
  title: string;
  onDismiss: () => void;
  children: ReactNode;
  size?: 'small' | 'large';
  focusHeading?: boolean;
}

export function GlassDialog({
  title,
  onDismiss,
  children,
  size = 'small',
  focusHeading = false,
}: GlassDialogProps) {
  const ref = useRef<HTMLDialogElement>(null);
  const titleId = useId();
  const heading = useRef<HTMLHeadingElement>(null);

  useLayoutEffect(() => {
    const dialog = ref.current;
    if (!dialog) return;
    const trigger = document.activeElement;
    dialog.showModal();
    if (focusHeading) heading.current?.focus();
    return () => {
      dialog.close();
      if (trigger instanceof HTMLElement && trigger.isConnected) {
        trigger.focus({ preventScroll: true });
      }
    };
  }, [focusHeading]);

  return (
    <dialog
      ref={ref}
      aria-labelledby={titleId}
      className="glass-dialog liquid-glass"
      data-size={size}
      onCancel={(event) => {
        event.preventDefault();
        onDismiss();
      }}
    >
      <h2
        ref={heading}
        id={titleId}
        tabIndex={focusHeading ? -1 : undefined}
        className="mb-3 text-xl font-semibold tracking-tight"
      >
        {title}
      </h2>
      {children}
    </dialog>
  );
}
