import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'models/payroll_models.dart';
import 'screens/home_screen.dart';
import 'screens/pdf_editor_screen.dart';
import 'screens/salary_slip_history_screen.dart';
import 'screens/salary_slip_wizard_screen.dart';
import 'theme/app_theme.dart';
import 'widgets/studio_ui.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  pdfrxFlutterInitialize();
  runApp(const MyToolsApp());
}

class MyToolsApp extends StatefulWidget {
  const MyToolsApp({super.key});

  @override
  State<MyToolsApp> createState() => _MyToolsAppState();
}

enum _Destination { home, pdf, salarySlip, history }

class _MyToolsAppState extends State<MyToolsApp> {
  _Destination _destination = _Destination.home;
  bool _isPdfDocumentActive = false;
  SavedSalarySlip? _editingSlip;
  int _historyRefreshToken = 0;

  void _select(_Destination destination) {
    if (_destination == destination) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _destination = destination);
  }

  @override
  Widget build(BuildContext context) {
    final hideBottomDock =
        _destination == _Destination.pdf && _isPdfDocumentActive;
    final accent =
        _destination == _Destination.home || _destination == _Destination.pdf
        ? AppColors.skyPrimary
        : AppColors.emeraldPrimary;

    return MaterialApp(
      title: 'DigiTools',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      builder: (_, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.systemOverlay,
        child: child ?? const SizedBox.shrink(),
      ),
      home: Builder(
        builder: (context) {
          final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 0;
          return PopScope(
            canPop: _destination == _Destination.home,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop) _select(_Destination.home);
            },
            child: Scaffold(
              body: StudioAmbientCanvas(
                accentColor: accent,
                child: SafeArea(
                  top: false,
                  bottom: keyboardVisible,
                  child: Column(
                    children: [
                      Expanded(
                        child: IndexedStack(
                          index: _destination.index,
                          children: [
                            HomeScreen(
                              onOpenPdfEditor: () => _select(_Destination.pdf),
                              onOpenSalarySlip: () =>
                                  _select(_Destination.salarySlip),
                              onOpenHistory: () =>
                                  _select(_Destination.history),
                            ),
                            PdfEditorScreen(
                              onDocumentActiveChanged: (active) {
                                if (_isPdfDocumentActive != active) {
                                  setState(() => _isPdfDocumentActive = active);
                                }
                              },
                            ),
                            SalarySlipWizardScreen(
                              editingSlip: _editingSlip,
                              onClearEditing: () =>
                                  setState(() => _editingSlip = null),
                              onSavedToHistory: () {
                                setState(() => _historyRefreshToken += 1);
                              },
                            ),
                            SalarySlipHistoryScreen(
                              refreshToken: _historyRefreshToken,
                              onCreateNew: () {
                                setState(() {
                                  _editingSlip = null;
                                  _destination = _Destination.salarySlip;
                                });
                              },
                              onEditSlip: (slip) {
                                setState(() {
                                  _editingSlip = slip;
                                  _destination = _Destination.salarySlip;
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                      if (!hideBottomDock && !keyboardVisible)
                        StudioBottomDock(
                          selectedIndex: _destination.index,
                          onSelected: (index) =>
                              _select(_Destination.values[index]),
                          items: const [
                            StudioBottomDockItem(
                              icon: Icons.home_outlined,
                              activeIcon: Icons.home_rounded,
                              label: 'Beranda',
                              accentColor: AppColors.skyBright,
                            ),
                            StudioBottomDockItem(
                              icon: Icons.description_outlined,
                              activeIcon: Icons.edit_document,
                              label: 'Bank Statement',
                              accentColor: AppColors.skyBright,
                            ),
                            StudioBottomDockItem(
                              icon: Icons.receipt_long_outlined,
                              activeIcon: Icons.receipt_long_rounded,
                              label: 'Slip Gaji',
                              accentColor: AppColors.emeraldBright,
                            ),
                            StudioBottomDockItem(
                              icon: Icons.inventory_2_outlined,
                              activeIcon: Icons.inventory_2_rounded,
                              label: 'Riwayat',
                              accentColor: AppColors.emeraldBright,
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
