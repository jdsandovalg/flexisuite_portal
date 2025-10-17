import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:intl/intl.dart';
import '../models/app_state.dart';

class ResidentListScreen extends StatefulWidget {
  const ResidentListScreen({Key? key}) : super(key: key);

  @override
  _ResidentListScreenState createState() => _ResidentListScreenState();
}

class _ResidentListScreenState extends State<ResidentListScreen> {
  List<Map<String, dynamic>> _residents = [];
  List<Map<String, dynamic>> _filteredResidents = [];
  bool _isLoading = true;
  String _searchQuery = '';
  int _sortColumnIndex = 0; // Default sort by name
  bool _sortAscending = true; // Default ascending
  final _rowsPerPageOptions = [15, 20, 25, 50, 100];

  @override
  void initState() {
    super.initState();
    _fetchResidents();
  }

  Future<void> _fetchResidents() async {
    final user = AppState.currentUser;
    if (user == null) {
      setState(() => _isLoading = false);
      return;
    }

    try {
      final response = await Supabase.instance.client.rpc(
        'list_residents_by_organization',
        params: {'p_organization_id': user.organizationId},
      );

      if (mounted) {
        final residentsList = List<Map<String, dynamic>>.from(response ?? []);
        setState(() {
          _residents = residentsList;
          _filteredResidents = residentsList;
          _isLoading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar los residentes: $error')),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  void _filterResidents(String query) {
    final filtered = _residents.where((resident) {
      final name = resident['full_name']?.toString().toLowerCase() ?? '';
      final address = resident['address']?.toString().toLowerCase() ?? '';
      final phone = resident['phone']?.toString().toLowerCase() ?? '';
      final legacy = resident['legacy']?.toString().toLowerCase() ?? '';
      final searchLower = query.toLowerCase();
      return name.contains(searchLower) ||
          address.contains(searchLower) ||
          phone.contains(searchLower) ||
          legacy.contains(searchLower);
    }).toList();

    setState(() {
      _searchQuery = query;
      _filteredResidents = filtered;
      // La paginación se resetea automáticamente en PaginatedDataTable
    });
  }

  void _onSort(int columnIndex, bool ascending) {
    setState(() {
      _sortColumnIndex = columnIndex;
      _sortAscending = ascending;
      _filteredResidents.sort((a, b) {
        dynamic aValue;
        dynamic bValue;

        switch (columnIndex) {
          case 0:
            aValue = a['full_name'];
            bValue = b['full_name'];
            break;
          case 1:
            aValue = a['address'];
            bValue = b['address'];
            break;
          case 2:
            aValue = a['phone'];
            bValue = b['phone'];
            break;
          case 3:
            aValue = a['legacy'];
            bValue = b['legacy'];
            break;
        }

        if (aValue == null && bValue == null) return 0;
        if (aValue == null) return ascending ? -1 : 1;
        if (bValue == null) return ascending ? 1 : -1;

        final comparison = aValue.compareTo(bValue);
        return ascending ? comparison : -comparison;
      });
    });
  }

  void _showResidentTokensDialog(String residentId, String residentName) {
    showDialog(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text('Tokens de $residentName'),
          content: SizedBox(
            width: double.maxFinite,
            child: StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) {
                // Usamos un FutureBuilder para cargar los tokens de forma asíncrona
                return FutureBuilder<List<Map<String, dynamic>>>(
                  future: _fetchTokensForResident(residentId),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    if (snapshot.hasError) {
                      return Center(child: Text('Error: ${snapshot.error}'));
                    }
                    if (!snapshot.hasData || snapshot.data!.isEmpty) {
                      return const Center(child: Text('Este residente no ha creado tokens.'));
                    }

                    final tokens = snapshot.data!;
                    return ListView.builder(
                      shrinkWrap: true,
                      itemCount: tokens.length,
                      itemBuilder: (context, index) {
                        final token = tokens[index];
                        final createdAt = token['created_at'] != null
                            ? DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(token['created_at']))
                            : 'N/A';
                        return ListTile(
                          title: Text('Token: ${token['token_code'] ?? 'N/A'}'),
                          subtitle: Text('Estado: ${token['status'] ?? 'N/A'} | Creado: $createdAt'),
                          leading: Icon(
                            token['status'] == 'active' ? Icons.check_circle : Icons.cancel,
                            color: token['status'] == 'active' ? Colors.green : Colors.red,
                          ),
                        );
                      },
                    );
                  },
                );
              },
            ),
          ),
          actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar'))],
        );
      },
    );
  }

  Future<List<Map<String, dynamic>>> _fetchTokensForResident(String residentId) async {
    final response = await Supabase.instance.client.rpc('get_tokens_by_resident', params: {'p_resident_user_id': residentId});
    return List<Map<String, dynamic>>.from(response ?? []);
  }
  @override
  Widget build(BuildContext context) {
    return Scaffold(
        body: Stack(
          children: [
            Center(
              child: Opacity(
                opacity: 0.1,
                child: Image.asset('assets/logo.png', fit: BoxFit.contain),
              ),
            ),
            Padding(
                    padding: const EdgeInsets.all(16.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 1000),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 8.0, vertical: 8.0),
                              child: Row(
                                children: [
                                  const SizedBox(width: 200), // Espacio para alinear con el dashboard
                                  Expanded(
                                    child: TextField(
                                      decoration: InputDecoration(
                                        hintText: 'Buscar residente...',
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(25.0),
                                          borderSide: BorderSide.none,
                                        ),
                                        filled: true,
                                        fillColor: Colors.grey.withOpacity(0.2),
                                        prefixIcon: const Icon(Icons.search),
                                        isDense: true,
                                      ),
                                      onChanged: _filterResidents,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: _isLoading
                              ? const Center(child: CircularProgressIndicator())
                              : _filteredResidents.isEmpty && _searchQuery.isNotEmpty
                                  ? const Center(child: Text('No se encontraron residentes con ese criterio.'))
                                  : SingleChildScrollView(
                                      child: SizedBox(
                                        width: double.infinity,
                                        child: PaginatedDataTable(
                                          // header: const Text('Residentes'), // Comentado para ganar espacio vertical
                                          rowsPerPage: 15,
                                          availableRowsPerPage: _rowsPerPageOptions,
                                          onRowsPerPageChanged: null, // Se puede implementar si se desea
                                          sortColumnIndex: _sortColumnIndex,
                                          sortAscending: _sortAscending,
                                          columns: [
                                            DataColumn(
                                              label: const Text('Nombre Completo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                              onSort: _onSort,
                                            ),
                                            DataColumn(
                                              label: const Text('Dirección', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                              onSort: _onSort,
                                            ),
                                            DataColumn(
                                              label: const Text('Teléfono', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                              onSort: _onSort,
                                            ),
                                            DataColumn(
                                              label: const Text('Legacy', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                                              onSort: _onSort,
                                            ),
                                            const DataColumn(label: Text('Tokens', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold))), // Nueva columna para acciones
                                          ],
                                          source: _ResidentDataSource(
                                            residents: _filteredResidents,
                                            onShowTokens: _showResidentTokensDialog,
                                          ),
                                        ),
                                      ),
                                    ),
                                  )                        
                      ],
                    ),
                  ),
          ],
        ),
      );
  }
}

class _ResidentDataSource extends DataTableSource {
  final List<Map<String, dynamic>> residents;
  final void Function(String residentId, String residentName) onShowTokens;

  _ResidentDataSource({required this.residents, required this.onShowTokens});

  @override
  DataRow? getRow(int index) {
    if (index >= residents.length) return null;
    final resident = residents[index];
    return DataRow(cells: [
      DataCell(SelectableText(resident['full_name'] ?? 'N/A')),
      DataCell(
        Row(
          children: [
            if (resident['flag_icon'] != null)
              Text('${resident['flag_icon']} ', style: const TextStyle(fontSize: 16)),
            Expanded(child: SelectableText(resident['address'] ?? 'N/A')),
          ],
        ),
      ),
      DataCell(Text(resident['phone'] ?? 'N/A')),
      DataCell(Text(resident['legacy']?.toString() ?? 'N/A')),
      DataCell(
        Tooltip(
          message: 'Disponible en el Plan Standard',
          child: IconButton(
            icon: Icon(Icons.qr_code_scanner, color: Colors.grey.withOpacity(0.5)),
            onPressed: null, // Botón desactivado
          ),
        ),
      ),
    ]);
  }

  @override
  bool get isRowCountApproximate => false;

  @override
  int get rowCount => residents.length;

  @override
  int get selectedRowCount => 0;
}