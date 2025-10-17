import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/app_state.dart';

class BankValidationScreen extends StatefulWidget {
  const BankValidationScreen({Key? key}) : super(key: key);

  @override
  _BankValidationScreenState createState() => _BankValidationScreenState();
}

class _BankValidationScreenState extends State<BankValidationScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _pendingPayments = [];
  List<Map<String, dynamic>> _filteredPayments = [];
  Map<String, dynamic>? _selectedPayment;
  final _notesController = TextEditingController();
  final _searchController = TextEditingController();
  bool _isApproving = false;

  @override
  void initState() {
    super.initState();
    _fetchPendingPayments();
    _searchController.addListener(_filterPayments);
  }

  @override
  void dispose() {
    _notesController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _fetchPendingPayments() async {
    setState(() {
      _isLoading = true;
      _selectedPayment = null;
    });

    final user = AppState.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: Usuario no autenticado.')));
      setState(() => _isLoading = false);
      return;
    }

    try {
      final response = await Supabase.instance.client.rpc(
        'manage_bank_validations',
        params: {'p_action': 'list', 'p_org_id': user.organizationId},
      );
      if (mounted) {
        setState(() {
          _pendingPayments = List<Map<String, dynamic>>.from(response ?? []);
          _filteredPayments = _pendingPayments;
          _isLoading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cargar pagos: $error')));
        setState(() => _isLoading = false);
      }
    }
  }

  void _filterPayments() {
    final query = _searchController.text.toLowerCase();
    setState(() {
      _filteredPayments = _pendingPayments.where((payment) {
        final userName = payment['user_name']?.toString().toLowerCase() ?? '';
        final bankName = payment['bank_name']?.toString().toLowerCase() ?? '';
        final feeName = payment['fee_name']?.toString().toLowerCase() ?? '';
        return userName.contains(query) || bankName.contains(query) || feeName.contains(query);
      }).toList();
    });
  }

  void _selectPayment(Map<String, dynamic> payment) {
    setState(() {
      _selectedPayment = payment;
      _notesController.text = payment['notes'] ?? '';
    });
  }

  Future<void> _approvePayment() async {
    if (_selectedPayment == null) return;

    setState(() => _isApproving = true);

    try {
      final response = await Supabase.instance.client.rpc(
        'manage_bank_validations', params: {
          'p_action': 'approve',
          'p_org_id': AppState.currentUser!.organizationId,
          'p_charge_id': _selectedPayment!['charge_id'],
          'p_notes': _notesController.text,
        }
      );

      if (mounted) {
        if (response['status'] == 'success') {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Pago aprobado exitosamente.'),
            backgroundColor: Colors.green,
          ));
          // Para una respuesta visual inmediata, eliminamos el pago de la lista local.
          setState(() {
            final chargeId = _selectedPayment!['charge_id'];
            _pendingPayments.removeWhere((p) => p['charge_id'] == chargeId);
            _filteredPayments.removeWhere((p) => p['charge_id'] == chargeId);
            _selectedPayment = null;
          });
        } else {
          throw Exception(response['message'] ?? 'Error desconocido al aprobar.');
        }
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error al aprobar el pago: $error'),
          backgroundColor: Colors.red,
        ));
      }
    } finally {
      if (mounted) {
        setState(() => _isApproving = false);
      }
    }
  }

  void _showImageDialog(String imageUrl) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800, maxHeight: 600),
          child: Stack(
            alignment: Alignment.topRight,
            children: [
              Image.network(imageUrl, fit: BoxFit.contain),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white, shadows: [Shadow(blurRadius: 4)]),
                onPressed: () => Navigator.of(context).pop(),
                tooltip: 'Cerrar',
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(''), // Título eliminado para un look más limpio
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchPendingPayments,
            tooltip: 'Refrescar',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                // Panel Izquierdo: Lista de Pagos
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: TextField(
                          controller: _searchController,
                          decoration: InputDecoration(
                            labelText: 'Buscar por usuario, banco o cuota...',
                            prefixIcon: const Icon(Icons.search),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(8.0)),
                          ),
                        ),
                      ),
                      Expanded(
                        child: _filteredPayments.isEmpty
                            ? const Center(child: Text('No hay pagos pendientes de validación.'))
                            : ListView.builder(
                                itemCount: _filteredPayments.length,
                                itemBuilder: (context, index) {
                                  final payment = _filteredPayments[index];
                                  final isSelected = _selectedPayment != null && _selectedPayment!['charge_id'] == payment['charge_id'];
                                  return Card(
                                    margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    color: isSelected ? Theme.of(context).colorScheme.primary.withOpacity(0.1) : null,
                                    child: ListTile(
                                      title: Text(payment['user_name'] ?? 'Usuario Desconocido'),
                                      subtitle: Text(
                                        '${payment['fee_name'] ?? 'Cuota'} - Q${(payment['amount'] as num?)?.toStringAsFixed(2) ?? '0.00'}\n'
                                        'Banco: ${payment['bank_name'] ?? 'N/A'}',
                                      ),
                                      trailing: Text(payment['payment_date'] != null
                                          ? DateFormat('dd/MM/yy').format(DateTime.parse(payment['payment_date']))
                                          : 'N/A'),
                                      onTap: () => _selectPayment(payment),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                // Panel Derecho: Detalle del Pago
                Expanded(
                  flex: 3,
                  child: _selectedPayment == null
                      ? const Center(child: Text('Seleccione un pago para ver los detalles.'))
                      : Column(
                          children: [
                            // Panel superior fijo con los detalles
                            Card(
                              margin: const EdgeInsets.all(16.0),
                              elevation: 2,
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    _buildDetailRow('Residente:', _selectedPayment!['user_name']),
                                    _buildDetailRow('Correo:', _selectedPayment!['email']),
                                    _buildDetailRow('Ubicación:', _selectedPayment!['location_path']?['path_text']),
                                    _buildDetailRow('Cuota:', _selectedPayment!['fee_name']),
                                    _buildDetailRow('Monto:', 'Q${(_selectedPayment!['amount'] as num?)?.toStringAsFixed(2) ?? '0.00'}'),
                                    _buildDetailRow('Fecha de Pago:', _selectedPayment!['payment_date'] != null
                                        ? DateFormat('dd/MM/yyyy').format(DateTime.parse(_selectedPayment!['payment_date']))
                                        : 'N/A'),
                                  ],
                                ),
                              ),
                            ),
                            // Panel inferior con scroll para imagen y acciones
                            Expanded( // Zona central para la imagen (con scroll si es necesario)
                              child: SingleChildScrollView(
                                padding: const EdgeInsets.all(16.0),
                                child: _selectedPayment!['payment_image'] != null
                                    ? Center(
                                        child: MouseRegion(
                                          cursor: SystemMouseCursors.click,
                                          child: GestureDetector(
                                            onTap: () => _showImageDialog(_selectedPayment!['payment_image']),
                                            child: Image.network(
                                              _selectedPayment!['payment_image'],
                                              fit: BoxFit.fitWidth,
                                              loadingBuilder: (context, child, progress) =>
                                                  progress == null ? child : const Center(child: CircularProgressIndicator()),
                                              errorBuilder: (context, error, stack) =>
                                                  const Center(child: Text('No se pudo cargar la imagen.')),
                                            ),
                                          ),
                                        ),
                                      )
                                    : const Center(child: Text('No hay imagen de comprobante.')),
                              ),
                            ),
                            // Panel inferior fijo con notas y botón de acción
                            Card(
                              margin: const EdgeInsets.all(16.0),
                              elevation: 4,
                              child: Padding(
                                padding: const EdgeInsets.all(16.0),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Notas de Administración', style: Theme.of(context).textTheme.titleMedium),
                                    const SizedBox(height: 8),
                                    TextField(
                                      controller: _notesController,
                                      maxLines: 2,
                                      decoration: const InputDecoration(
                                        border: OutlineInputBorder(),
                                        hintText: 'Añadir notas sobre la validación...',
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    SizedBox(
                                      width: double.infinity,
                                      child: ElevatedButton.icon(
                                        icon: const Icon(Icons.check_circle_outline),
                                        label: const Text('Aprobar Pago'),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.green,
                                          foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 16),
                                        ),
                                        onPressed: _isApproving ? null : _approvePayment,
                                      ),
                                    ),
                                    if (_isApproving)
                                      const Padding(
                                        padding: EdgeInsets.only(top: 8.0),
                                        child: Center(child: CircularProgressIndicator()),
                                      ),
                                  ],
                                ),
                                  ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
    );
  }

  Widget _buildDetailRow(String label, String? value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(width: 8),
          Expanded(child: Text(value ?? 'N/A')),
        ],
      ),
    );
  }
}