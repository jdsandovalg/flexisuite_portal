import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/app_state.dart';
import '../providers/i18n_provider.dart';

class FeeChargeGenerationScreen extends StatefulWidget {
  const FeeChargeGenerationScreen({super.key});

  @override
  _FeeChargeGenerationScreenState createState() => _FeeChargeGenerationScreenState();
}

class _FeeChargeGenerationScreenState extends State<FeeChargeGenerationScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _organizationFees = [];
  List<Map<String, dynamic>> _residents = [];
  List<Map<String, dynamic>> _charges = [];

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    setState(() => _isLoading = true);
    final user = AppState.currentUser;
    if (user == null) {
      _showSnackBar('Error: Usuario no autenticado.', isError: true);
      setState(() => _isLoading = false);
      return;
    }
    try {
      final feesResponse = await Supabase.instance.client
          .from('user_location_fees')
          .select('*')
          .eq('organization_id', user.organizationId)
          .eq('is_active', true);

      final residentsResponse = await Supabase.instance.client
          .from('users')
          .select('id, first_name, last_name, email');

      final chargesResponse = await Supabase.instance.client
          .from('user_fee_charges')
          .select('*');

      setState(() {
        _organizationFees = List<Map<String, dynamic>>.from(feesResponse);
        _residents = List<Map<String, dynamic>>.from(residentsResponse);
        _charges = List<Map<String, dynamic>>.from(chargesResponse);
        _isLoading = false;
      });
    } catch (error) {
      _showSnackBar('Error al cargar datos: $error', isError: true);
      setState(() => _isLoading = false);
    }
  }

  void _showSnackBar(String message, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? Colors.red : Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final i18n = Provider.of<I18nProvider>(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(i18n.t('feeChargeGeneration.title')),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                // Panel de Asignaciones Activas
                Expanded(
                  child: Column(
                    children: [
                      Text(i18n.t('feeChargeGeneration.organizationFees')),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _organizationFees.length,
                          itemBuilder: (context, index) {
                            final fee = _organizationFees[index];
                            return ListTile(
                              title: Text(fee['name'] ?? 'Sin nombre'),
                              subtitle: Text('Monto: ${fee['amount']}'),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                // Panel de Residentes
                Expanded(
                  child: Column(
                    children: [
                      Text(i18n.t('feeChargeGeneration.residents')),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _residents.length,
                          itemBuilder: (context, index) {
                            final resident = _residents[index];
                            return ListTile(
                              title: Text('${resident['first_name']} ${resident['last_name']}'),
                              subtitle: Text(resident['email'] ?? ''),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                // Panel de Cargos Generados
                Expanded(
                  child: Column(
                    children: [
                      Text(i18n.t('feeChargeGeneration.charges')),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _charges.length,
                          itemBuilder: (context, index) {
                            final charge = _charges[index];
                            return ListTile(
                              title: Text('Cargo ID: ${charge['id']}'),
                              subtitle: Text('Fecha: ${charge['charge_date']}'),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }
}
