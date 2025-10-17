import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/app_state.dart';

class TicketManagementScreen extends StatefulWidget {
  const TicketManagementScreen({Key? key}) : super(key: key);

  @override
  _TicketManagementScreenState createState() => _TicketManagementScreenState();
}

class _TicketManagementScreenState extends State<TicketManagementScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _tickets = [];
  Map<String, dynamic>? _selectedTicket;
  final _adminCommentController = TextEditingController();
  bool _isUpdating = false;
  bool _allowAdminCloseTicket = false;
  String _selectedStatusFilter = 'open'; // Estado inicial del filtro

  @override
  void initState() {
    super.initState();
    _checkPermissions();
    _fetchTickets();
  }

  void _checkPermissions() {
    // Buscar el parámetro en la lista cargada en AppState
    final param = AppState.parameters.firstWhere(
      (p) => p['parameter_id'] == 'ALLOW_ADMIN_CLOSE_TICKET',
      orElse: () => {},
    );

    // El valor puede estar en 'value_boolean' o 'value_text'
    final value = param['value_boolean'] ?? (param['value_text']?.toLowerCase() == 'true');

    if (mounted) {
      setState(() {
        _allowAdminCloseTicket = value == true;
      });
    }
  }

  Future<void> _fetchTickets() async {
    setState(() {
      _isLoading = true;
      _selectedTicket = null; // Deseleccionar al refrescar
    });

    final user = AppState.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error: Usuario no autenticado.')));
      setState(() => _isLoading = false);
      return;
    }

    try {
      // Ahora usamos la función RPC que ya incluye el location_path.
      // Para un admin, llamamos a la función sin p_creator_id para obtener todos los tickets de la organización.
      // La función debe estar preparada para devolver todos los tickets de la organización si p_creator_id es NULL.
      // Si la función no lo hace, se necesitaría una función específica para admin.
      // Asumiendo que sí lo hace, la llamada sería:
      final response = await Supabase.instance.client.rpc(
        'get_active_tickets', // Usando la función que sí existe
        params: {
          'org_id': user.organizationId, // El parámetro se llama 'org_id' y espera un uuid
        },
      );

      if (mounted) {
        // La función devuelve un objeto JSON, necesitamos extraer la lista de tickets.
        final ticketData = response as Map<String, dynamic>? ?? {};
        final ticketsList = ticketData['tickets_active'] as List<dynamic>? ?? [];
        setState(() {
          _tickets = List<Map<String, dynamic>>.from(ticketsList);
          _isLoading = false;
        });
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al cargar tickets: $error')));
        setState(() => _isLoading = false);
      }
    }
  }

  void _selectTicket(Map<String, dynamic> ticket) {
    setState(() {
      _selectedTicket = ticket;
      _adminCommentController.clear();
    });
  }

  Future<void> _updateTicket({bool closeTicket = false}) async {
    if (_selectedTicket == null) return;

    final newComment = _adminCommentController.text.trim();
    if (newComment.isEmpty && !closeTicket) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('El comentario no puede estar vacío.')));
      return;
    }

    setState(() => _isUpdating = true);

    try {
      String commentToAppend = '';
      if (newComment.isNotEmpty) {
        // Reemplazar saltos de línea por espacios para que sea un texto continuo.
        final sanitizedComment = newComment.replaceAll(RegExp(r'\s+'), ' ');
        final timestamp = DateFormat('yyyy-MM-dd HH:mm:ss').format(DateTime.now());
        commentToAppend = ' //${timestamp}// ${sanitizedComment}';
      }

      if (closeTicket) {
        // Si se va a cerrar, primero actualizamos el comentario (si hay) y luego cerramos.
        if (commentToAppend.isNotEmpty) {
          await Supabase.instance.client.rpc('manage_ticket_resident', params: {
            'p_action': 'update',
            'p_ticket_id': _selectedTicket!['ticket_id'],
            'p_description': commentToAppend, // Solo el nuevo comentario
            'p_last_updated_by': AppState.currentUser!.id,
          });
        }
        // Ahora cerramos el ticket.
        await Supabase.instance.client.rpc('manage_ticket_resident', params: {
          'p_action': 'close',
          'p_ticket_id': _selectedTicket!['ticket_id'],
          'p_last_updated_by': AppState.currentUser!.id,
        });
      } else {
        // Si solo se actualiza el comentario, usamos la función RPC
        await Supabase.instance.client.rpc('manage_ticket_resident', params: {
          'p_action': 'update',
          'p_ticket_id': _selectedTicket!['ticket_id'],
          'p_description': commentToAppend, // Solo el nuevo comentario
          'p_last_updated_by': AppState.currentUser!.id,
        });
      }

      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(closeTicket ? 'Ticket cerrado exitosamente.' : 'Comentario agregado exitosamente.'),
        backgroundColor: Colors.green,
      ));

    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error al actualizar el ticket: $error'),
          backgroundColor: Colors.red,
        ));
      }
    } finally {
      if (mounted) {
        // Refrescar la lista de tickets desde la base de datos y detener el indicador de carga.
        // Esto se hace en el finally para asegurar que la UI se actualice siempre.
        await _fetchTickets();
        setState(() => _isUpdating = false); // Se detiene después de recargar
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de Tickets'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _fetchTickets,
            tooltip: 'Refrescar',
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                // Panel Derecho (Lista de Tickets) - Lo ponemos a la izquierda para un flujo natural LTR
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      _buildStatusFilter(), // Nuevo widget de filtro
                      const Divider(height: 1),
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final filteredTickets = _tickets.where((t) => t['status'] == _selectedStatusFilter).toList();
                            if (filteredTickets.isEmpty) {
                              return Center(child: Text('No hay tickets con el estado "$_selectedStatusFilter".'));
                            }
                            return ListView.builder(
                              itemCount: filteredTickets.length,
                              itemBuilder: (context, index) {
                                final ticket = filteredTickets[index];
                                final isSelected = _selectedTicket != null && _selectedTicket!['ticket_id'] == ticket['ticket_id'];
                                final cardColor = _getCardColor(ticket['color'] as String?);
                                return Card(
                                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  color: isSelected ? Theme.of(context).colorScheme.primary.withOpacity(0.2) : cardColor,
                                  child: ListTile(
                                    title: Text('#${ticket['ticket_code'] ?? 'S/C'} - ${ticket['status']?.toUpperCase() ?? ''}'),
                                    subtitle: Text(
                                      'Prioridad: ${ticket['priority'] ?? 'N/A'}\n'
                                      'Ubicación: ${ticket['location_path']?['path_text'] ?? 'Cargando...'}\n'
                                      'Creado: ${ticket['created_at'] != null ? DateFormat('dd/MM/yy HH:mm').format(DateTime.parse(ticket['created_at'])) : 'N/A'}',
                                    ),
                                    isThreeLine: true,
                                    onTap: () => _selectTicket(ticket),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),
                // Panel Izquierdo (Detalle del Ticket) - Lo ponemos a la derecha
                Expanded(
                  flex: 3,
                  child: _selectedTicket == null
                      ? const Center(child: Text('Seleccione un ticket para ver los detalles.'))
                      : Padding(
                          padding: const EdgeInsets.all(16.0),
                          child: Column( // Usamos Column para dividir la sección de detalles y la de acciones
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            RichText(
                              text: TextSpan(
                                style: Theme.of(context).textTheme.headlineSmall,
                                children: [
                                  const TextSpan(text: 'Detalle del Ticket '),
                                  TextSpan(text: '#${_selectedTicket!['ticket_code']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                                ],
                              ),
                            ),
                            const SizedBox(height: 16),
                            _buildDetailCard(), // Panel de descripción con scroll
                            const SizedBox(height: 16),
                            _buildInfoCard(), // Nuevo panel con información adicional
                            const SizedBox(height: 16),
                            _buildCommentCard(), // Panel de acciones fijo
                          ],
                        ),
                      ),
                ),
              ],
            ),
    );
  }

  Widget _buildDetailCard() {
    return Expanded( // Hace que este widget ocupe el espacio disponible entre el título y las acciones
      child: Card(
        elevation: 2,
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Descripción Original y Comentarios', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(8.0),
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: Colors.yellow.shade50, // Fondo amarillo suave
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: SingleChildScrollView( // Scroll interno para el texto
                    child: SelectableText(_selectedTicket!['description'] ?? 'Sin descripción.'),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInfoCard() {
    final ticket = _selectedTicket!;
    final createdAt = ticket['created_at'] != null
        ? DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(ticket['created_at']))
        : 'N/A';
    final updatedAt = ticket['last_updated_at'] != null
        ? DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(ticket['last_updated_at']))
        : 'N/A';

    return Card(
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _buildInfoColumn('Estado', ticket['status']?.toString().toUpperCase() ?? 'N/A'),
                _buildInfoColumn('Ubicación', ticket['location_path']?['path_text'] ?? 'N/A', flex: 2),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoColumn('Fecha de Creación', createdAt),
                _buildInfoColumn('Última Actualización', updatedAt, flex: 2),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCommentCard() {
    final isTicketClosed = _selectedTicket!['status'] == 'closed';
    return Card( // Este Card ahora no tiene scroll y se mantiene en su posición
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min, // Para que no ocupe más espacio del necesario
          children: [            
            RichText(
              text: TextSpan(
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                children: [
                  const TextSpan(text: 'Acciones de Administrador '),
                  TextSpan(
                    text: '(Por favor agregue sus comentarios)',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontStyle: FontStyle.italic, color: Colors.grey.shade700),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _adminCommentController,
              decoration: const InputDecoration(
                labelText: 'Comentarios del administrador',
                hintText: 'Añada un nuevo comentario aquí...',
                border: OutlineInputBorder(), filled: true, fillColor: Colors.white,
              ),
              maxLines: 3,
              enabled: !isTicketClosed,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.comment),
                  label: const Text('Actualizar Comentario'),
                  style: ElevatedButton.styleFrom(backgroundColor: Colors.green),
                  onPressed: _isUpdating || isTicketClosed ? null : () => _updateTicket(),
                ),
                const SizedBox(width: 12),
                ElevatedButton.icon(
                  icon: const Icon(Icons.close),
                  label: const Text('Cerrar Ticket'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _allowAdminCloseTicket && !isTicketClosed ? Colors.red : Colors.grey,
                  ),
                  onPressed: _isUpdating || !_allowAdminCloseTicket || isTicketClosed ? null : () => _updateTicket(closeTicket: true),
                ),
              ],
            ),
            if (_isUpdating) const Padding(padding: EdgeInsets.only(top: 8.0), child: Center(child: CircularProgressIndicator())),
          ],
        ),
      ),
    );
  }

  Color _getCardColor(String? colorName) {
    switch (colorName?.toLowerCase()) {
      case 'green':
        return Colors.green.shade50;
      case 'yellow':
        return Colors.yellow.shade50;
      case 'orange':
        return Colors.orange.shade50;
      case 'red':
        return Colors.red.shade50;
      case 'gray':
        return Colors.grey.shade200;
      default:
        return Colors.white;
    }
  }

  Color _getChipBackgroundColor(String status) {
    switch (status) {
      case 'open':
        return Colors.green.shade100;
      case 'in_progress':
        return Colors.yellow.shade100;
      case 'resolved':
        return Colors.blue.shade100;
      case 'closed':
        return Colors.red.shade100;
      default:
        return Colors.grey.shade200;
    }
  }

  Widget _buildInfoColumn(String label, String value, {int flex = 1}) {
    return Expanded(
      flex: flex,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.grey)),
          const SizedBox(height: 4),
          Text(value),
        ],
      ),
    );
  }

  Widget _buildStatusFilter() {
    final Map<String, String> statuses = {
      'open': 'Abiertos',
      'in_progress': 'En Progreso',
      'resolved': 'Resueltos',
      'closed': 'Cerrados',
    };

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4.0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: statuses.entries.map((entry) {
            final isSelected = _selectedStatusFilter == entry.key;
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              child: ChoiceChip(
                label: Text(entry.value),
                selected: isSelected,
                onSelected: (selected) {
                  if (selected) setState(() => _selectedStatusFilter = entry.key.toLowerCase());
                },
                backgroundColor: _getChipBackgroundColor(entry.key),
                selectedColor: Theme.of(context).colorScheme.primary,
                labelStyle: const TextStyle(color: Colors.black), // Texto siempre negro
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}
