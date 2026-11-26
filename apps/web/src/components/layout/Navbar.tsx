import { Link } from '@tanstack/react-router';
import { AnimatePresence, motion } from 'framer-motion';
import { FileEdit, Menu, Receipt, Sparkles, X } from 'lucide-react';
import { useEffect, useState } from 'react';

export function Navbar() {
  const [isScrolled, setIsScrolled] = useState(false);
  const [isMobileMenuOpen, setIsMobileMenuOpen] = useState(false);

  useEffect(() => {
    const handleScroll = () => {
      setIsScrolled(window.scrollY > 20);
    };
    window.addEventListener('scroll', handleScroll);
    return () => window.removeEventListener('scroll', handleScroll);
  }, []);

  return (
    <header
      className={`fixed top-0 left-0 right-0 z-50 transition-all duration-300 ${
        isScrolled
          ? 'bg-dark-900/80 backdrop-blur-md border-b border-dark-700/50 py-4'
          : 'bg-transparent py-6'
      }`}
    >
      <div className="max-w-7xl mx-auto px-6 md:px-8">
        <div className="flex items-center justify-between">
          {/* Logo */}
          <Link to="/" className="flex items-center gap-3 group">
            <div className="w-10 h-10 rounded-xl bg-linear-to-br from-primary-500 to-primary-600 flex items-center justify-center group-hover:scale-105 transition-transform">
              <Sparkles className="w-5 h-5 text-white" />
            </div>
            <div>
              <h1 className="text-xl font-bold text-white tracking-tight">DocuTools</h1>
            </div>
          </Link>

          {/* Desktop Nav */}
          <nav className="hidden md:flex items-center gap-8">
            <Link
              to="/"
              className="text-sm font-medium text-dark-300 hover:text-white transition-colors"
            >
              Home
            </Link>
            <div className="relative group">
              <span className="text-sm font-medium text-dark-300 hover:text-white transition-colors cursor-pointer flex items-center gap-1">
                Products
              </span>
              <div className="absolute top-full left-1/2 -translate-x-1/2 mt-4 w-64 p-2 rounded-2xl bg-dark-800 border border-dark-700/50 shadow-xl opacity-0 invisible group-hover:opacity-100 group-hover:visible transition-all duration-200">
                <Link
                  to="/pdf-editor"
                  className="flex items-center gap-3 p-3 rounded-xl hover:bg-dark-700/50 transition-colors"
                >
                  <div className="w-10 h-10 rounded-lg bg-blue-500/10 flex items-center justify-center">
                    <FileEdit className="w-5 h-5 text-blue-400" />
                  </div>
                  <div>
                    <div className="text-sm font-semibold text-white">Bank Statement</div>
                    <div className="text-xs text-dark-400">Edit PDF files easily</div>
                  </div>
                </Link>
                <Link
                  to="/salary-slip"
                  className="flex items-center gap-3 p-3 rounded-xl hover:bg-dark-700/50 transition-colors mt-1"
                >
                  <div className="w-10 h-10 rounded-lg bg-emerald-500/10 flex items-center justify-center">
                    <Receipt className="w-5 h-5 text-emerald-400" />
                  </div>
                  <div>
                    <div className="text-sm font-semibold text-white">Salary Slip</div>
                    <div className="text-xs text-dark-400">Generate custom slips</div>
                  </div>
                </Link>
              </div>
            </div>
          </nav>

          {/* Actions */}
          <div className="hidden md:flex items-center gap-4">
            <Link
              to="/pdf-editor"
              className="px-5 py-2.5 rounded-xl text-sm font-semibold text-white bg-dark-700 hover:bg-dark-600 transition-colors"
            >
              Open Editor
            </Link>
            <Link
              to="/salary-slip"
              className="px-5 py-2.5 rounded-xl text-sm font-semibold text-white bg-linear-to-r from-primary-500 to-primary-600 hover:from-primary-400 hover:to-primary-500 shadow-lg shadow-primary-500/25 transition-all hover:scale-105"
            >
              Create Slip
            </Link>
          </div>

          {/* Mobile Menu Toggle */}
          <button
            type="button"
            onClick={() => setIsMobileMenuOpen(!isMobileMenuOpen)}
            className="md:hidden p-2 text-dark-300 hover:text-white transition-colors"
          >
            {isMobileMenuOpen ? <X className="w-6 h-6" /> : <Menu className="w-6 h-6" />}
          </button>
        </div>
      </div>

      {/* Mobile Nav */}
      <AnimatePresence>
        {isMobileMenuOpen && (
          <motion.div
            initial={{ opacity: 0, height: 0 }}
            animate={{ opacity: 1, height: 'auto' }}
            exit={{ opacity: 0, height: 0 }}
            className="md:hidden bg-dark-900 border-b border-dark-700/50 overflow-hidden"
          >
            <div className="px-6 py-4 flex flex-col gap-4">
              <Link
                to="/"
                onClick={() => setIsMobileMenuOpen(false)}
                className="text-sm font-medium text-dark-300 hover:text-white py-2"
              >
                Home
              </Link>
              <div className="h-px bg-dark-700/50" />
              <div className="text-xs font-semibold text-dark-500 uppercase tracking-wider">
                Products
              </div>
              <Link
                to="/pdf-editor"
                onClick={() => setIsMobileMenuOpen(false)}
                className="flex items-center gap-3 p-2 rounded-xl hover:bg-dark-800"
              >
                <FileEdit className="w-5 h-5 text-blue-400" />
                <span className="text-sm font-medium text-white">Bank Statement Editor</span>
              </Link>
              <Link
                to="/salary-slip"
                onClick={() => setIsMobileMenuOpen(false)}
                className="flex items-center gap-3 p-2 rounded-xl hover:bg-dark-800"
              >
                <Receipt className="w-5 h-5 text-emerald-400" />
                <span className="text-sm font-medium text-white">Salary Slip Generator</span>
              </Link>
            </div>
          </motion.div>
        )}
      </AnimatePresence>
    </header>
  );
}
