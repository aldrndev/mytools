import { Link } from '@tanstack/react-router';
import { motion } from 'framer-motion';
import {
  ArrowRight,
  CheckCircle2,
  FileEdit,
  Layers,
  Receipt,
  ShieldCheck,
  Zap,
} from 'lucide-react';

export function LandingPage() {
  return (
    <div className="flex overflow-hidden flex-col w-full">
      {/* Hero Section */}
      <section className="relative pt-20 pb-32 px-6 md:px-8 flex items-center justify-center min-h-[90vh]">
        {/* Background Gradients */}
        <div className="overflow-hidden absolute inset-0 pointer-events-none">
          <div className="absolute top-1/4 left-1/4 w-96 h-96 bg-primary-500/20 rounded-full blur-[128px] mix-blend-screen" />
          <div className="absolute bottom-1/4 right-1/4 w-96 h-96 bg-emerald-500/20 rounded-full blur-[128px] mix-blend-screen" />
        </div>

        <div className="z-10 mx-auto max-w-4xl text-center">
          <motion.div
            initial={{ opacity: 0, y: 20 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.5 }}
          >
            <div className="inline-flex gap-2 items-center px-3 py-1 mb-8 text-sm rounded-full border bg-dark-800 border-dark-700 text-primary-400">
              <span className="w-2 h-2 rounded-full animate-pulse bg-primary-500" />
              Platform Dokumen & Slip Gaji Terbaik
            </div>
            <h1 className="mb-8 text-5xl font-bold tracking-tight leading-tight text-white md:text-7xl">
              Kelola Dokumen Anda dengan{' '}
              <span className="text-transparent bg-clip-text bg-linear-to-r to-emerald-400 from-primary-400">
                Lebih Cerdas
              </span>
            </h1>
            <p className="mx-auto mb-10 max-w-2xl text-lg leading-relaxed md:text-xl text-dark-300">
              Buat slip gaji profesional sesuai standar Indonesia dan edit mutasi bank dalam
              hitungan detik. Gratis, aman, dan tanpa perlu registrasi.
            </p>

            <div className="flex flex-col gap-4 justify-center items-center sm:flex-row">
              <Link
                to="/salary-slip"
                className="flex gap-2 justify-center items-center px-8 py-4 w-full text-lg font-semibold text-white bg-linear-to-r rounded-2xl shadow-lg transition-all sm:w-auto from-primary-600 to-primary-500 hover:from-primary-500 hover:to-primary-400 shadow-primary-500/25 hover:scale-105 group"
              >
                Buat Slip Gaji
                <ArrowRight className="w-5 h-5 transition-transform group-hover:translate-x-1" />
              </Link>
              <Link
                to="/pdf-editor"
                className="flex gap-2 justify-center items-center px-8 py-4 w-full text-lg font-semibold text-white rounded-2xl border transition-all sm:w-auto bg-dark-800 border-dark-700 hover:bg-dark-700 hover:border-dark-600"
              >
                Edit Dokumen PDF
              </Link>
            </div>
          </motion.div>

          <motion.div
            initial={{ opacity: 0, y: 40 }}
            animate={{ opacity: 1, y: 0 }}
            transition={{ duration: 0.7, delay: 0.2 }}
            className="grid grid-cols-1 gap-6 mt-20 text-left md:grid-cols-3"
          >
            <div className="p-6 rounded-2xl border backdrop-blur-xl glass-card border-dark-700/50 bg-dark-800/50">
              <div className="flex justify-center items-center mb-4 w-10 h-10 rounded-lg bg-emerald-500/20">
                <Zap className="w-5 h-5 text-emerald-400" />
              </div>
              <h3 className="mb-2 font-semibold text-white">Instan & Cepat</h3>
              <p className="text-sm text-dark-400">
                Generate dokumen dalam hitungan detik tanpa perlu instalasi aplikasi.
              </p>
            </div>
            <div className="p-6 rounded-2xl border backdrop-blur-xl glass-card border-dark-700/50 bg-dark-800/50">
              <div className="flex justify-center items-center mb-4 w-10 h-10 rounded-lg bg-blue-500/20">
                <ShieldCheck className="w-5 h-5 text-blue-400" />
              </div>
              <h3 className="mb-2 font-semibold text-white">Aman & Privat</h3>
              <p className="text-sm text-dark-400">
                Data Anda diproses lokal di browser. Tidak ada data yang disimpan di server.
              </p>
            </div>
            <div className="p-6 rounded-2xl border backdrop-blur-xl glass-card border-dark-700/50 bg-dark-800/50">
              <div className="flex justify-center items-center mb-4 w-10 h-10 rounded-lg bg-purple-500/20">
                <Layers className="w-5 h-5 text-purple-400" />
              </div>
              <h3 className="mb-2 font-semibold text-white">Template Lengkap</h3>
              <p className="text-sm text-dark-400">
                Tersedia berbagai template profesional yang disesuaikan dengan kebutuhan Anda.
              </p>
            </div>
          </motion.div>
        </div>
      </section>

      {/* Features Section */}
      <section className="relative px-6 py-24 md:px-8 bg-dark-900 border-y border-dark-800/50">
        <div className="mx-auto max-w-7xl">
          <div className="mb-16 text-center">
            <h2 className="mb-6 text-3xl font-bold text-white md:text-5xl">
              Alat yang Didesain untuk Anda
            </h2>
            <p className="mx-auto max-w-2xl text-dark-300">
              Pilih dari rangkaian alat kami yang dirancang khusus untuk memudahkan urusan
              administrasi dan dokumen Anda.
            </p>
          </div>

          <div className="grid grid-cols-1 gap-8 md:grid-cols-2 lg:gap-12">
            {/* Salary Slip Feature */}
            <motion.div
              initial={{ opacity: 0, x: -20 }}
              whileInView={{ opacity: 1, x: 0 }}
              viewport={{ once: true }}
              className="relative group"
            >
              <div className="absolute inset-0 -m-4 bg-linear-to-br to-transparent rounded-3xl transition-colors from-emerald-500/5 group-hover:from-emerald-500/10" />
              <div className="flex relative flex-col p-8 h-full border transition-all duration-300 glass-card md:p-10 border-dark-700/50 hover:border-emerald-500/50">
                <div className="flex justify-center items-center mb-8 w-16 h-16 bg-linear-to-br from-emerald-500 to-emerald-600 rounded-2xl shadow-lg shadow-emerald-500/25">
                  <Receipt className="w-8 h-8 text-white" />
                </div>
                <h3 className="mb-4 text-2xl font-bold text-white">Slip Gaji Generator</h3>
                <p className="flex-1 mb-8 leading-relaxed text-dark-300">
                  Buat slip gaji profesional dengan kalkulasi otomatis untuk PPh 21 dan BPJS.
                  Sempurna untuk HRD dan pemilik usaha.
                </p>
                <ul className="mb-8 space-y-3">
                  {[
                    'Kalkulasi PPh 21 TER Otomatis',
                    'Perhitungan BPJS Kesehatan & Ketenagakerjaan',
                    'Pilihan Tema & Template Profesional',
                    'Export langsung ke PDF',
                  ].map((item) => (
                    <li key={item} className="flex gap-3 items-start">
                      <CheckCircle2 className="w-5 h-5 text-emerald-500 shrink-0 mt-0.5" />
                      <span className="text-sm text-dark-300">{item}</span>
                    </li>
                  ))}
                </ul>
                <Link
                  to="/salary-slip"
                  className="inline-flex items-center font-semibold text-emerald-400 hover:text-emerald-300 group/link"
                >
                  Mulai Buat Slip Gaji
                  <ArrowRight className="ml-2 w-5 h-5 transition-transform group-hover/link:translate-x-1" />
                </Link>
              </div>
            </motion.div>

            {/* PDF Editor Feature */}
            <motion.div
              initial={{ opacity: 0, x: 20 }}
              whileInView={{ opacity: 1, x: 0 }}
              viewport={{ once: true }}
              className="relative group"
            >
              <div className="absolute inset-0 -m-4 bg-linear-to-br to-transparent rounded-3xl transition-colors from-blue-500/5 group-hover:from-blue-500/10" />
              <div className="flex relative flex-col p-8 h-full border transition-all duration-300 glass-card md:p-10 border-dark-700/50 hover:border-blue-500/50">
                <div className="flex justify-center items-center mb-8 w-16 h-16 bg-linear-to-br from-blue-500 to-blue-600 rounded-2xl shadow-lg shadow-blue-500/25">
                  <FileEdit className="w-8 h-8 text-white" />
                </div>
                <h3 className="mb-4 text-2xl font-bold text-white">Bank Statement Editor</h3>
                <p className="flex-1 mb-8 leading-relaxed text-dark-300">
                  Edit teks dalam dokumen PDF mutasi bank dengan mudah sambil mempertahankan format
                  asli dokumen.
                </p>
                <ul className="mb-8 space-y-3">
                  {[
                    'Edit teks secara langsung (WYSIWYG)',
                    'Pertahankan font dan layout asli',
                    'Kalkulasi saldo otomatis (Smart Edit)',
                    'Preview real-time sebelum export',
                  ].map((item) => (
                    <li key={item} className="flex gap-3 items-start">
                      <CheckCircle2 className="w-5 h-5 text-blue-500 shrink-0 mt-0.5" />
                      <span className="text-sm text-dark-300">{item}</span>
                    </li>
                  ))}
                </ul>
                <Link
                  to="/pdf-editor"
                  className="inline-flex items-center font-semibold text-blue-400 hover:text-blue-300 group/link"
                >
                  Mulai Edit Dokumen
                  <ArrowRight className="ml-2 w-5 h-5 transition-transform group-hover/link:translate-x-1" />
                </Link>
              </div>
            </motion.div>
          </div>
        </div>
      </section>

      {/* CTA Section */}
      <section className="overflow-hidden relative px-6 py-32 md:px-8">
        <div className="absolute inset-0 bg-linear-to-b from-dark-950 to-primary-950/20" />
        <div className="relative z-10 mx-auto max-w-4xl text-center">
          <h2 className="mb-6 text-4xl font-bold text-white md:text-5xl">Siap untuk Memulai?</h2>
          <p className="mb-10 text-xl text-dark-300">
            Bergabung dengan ribuan pengguna lainnya yang telah menyederhanakan manajemen dokumen
            mereka.
          </p>
          <div className="flex flex-col gap-4 justify-center items-center sm:flex-row">
            <Link
              to="/salary-slip"
              className="flex justify-center items-center px-8 py-4 w-full text-lg font-bold text-white rounded-2xl transition-all sm:w-auto bg-primary-600 hover:bg-primary-500"
            >
              Coba Sekarang Secara Gratis
            </Link>
          </div>
        </div>
      </section>
    </div>
  );
}
