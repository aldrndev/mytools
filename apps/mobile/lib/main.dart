import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';

import 'models/payroll_models.dart';
import 'screens/pdf_editor_screen.dart';
import 'screens/salary_slip_history_screen.dart';
import 'screens/salary_slip_wizard_screen.dart';
import 'theme/app_theme.dart';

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

class _MyToolsAppState extends State<MyToolsApp> {
  int _selectedIndex = 0;
  SavedSalarySlip? _editingSlip;
  int _historyRefreshToken = 0;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyTools Offline',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      home: Scaffold(
        body: IndexedStack(
          index: _selectedIndex,
          children: [
            const PdfEditorScreen(),
            SalarySlipWizardScreen(
              editingSlip: _editingSlip,
              onClearEditing: () => setState(() => _editingSlip = null),
              onSavedToHistory: () {
                setState(() => _historyRefreshToken += 1);
              },
            ),
            SalarySlipHistoryScreen(
              refreshToken: _historyRefreshToken,
              onCreateNew: () {
                setState(() {
                  _editingSlip = null;
                  _selectedIndex = 1;
                });
              },
              onEditSlip: (slip) {
                setState(() {
                  _editingSlip = slip;
                  _selectedIndex = 1;
                });
              },
            ),
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _selectedIndex,
          onDestinationSelected: (idx) => setState(() => _selectedIndex = idx),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.edit_document),
              label: 'PDF Editor',
            ),
            NavigationDestination(
              icon: Icon(Icons.receipt_long_outlined),
              selectedIcon: Icon(Icons.receipt_long),
              label: 'Slip Gaji',
            ),
            NavigationDestination(
              icon: Icon(Icons.history_outlined),
              selectedIcon: Icon(Icons.history),
              label: 'Riwayat',
            ),
          ],
        ),
      ),
    );
  }
}
