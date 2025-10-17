import 'package:flutter/material.dart';
import 'dart:async';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/app_state.dart';

class DashboardSecurityTokens extends StatefulWidget {
  const DashboardSecurityTokens({Key? key}) : super(key: key);

  @override
  State<DashboardSecurityTokens> createState() =>
      _DashboardSecurityTokensState();
}

class _DashboardSecurityTokensState extends State<DashboardSecurityTokens> {
  String _searchQuery = '';
  List<dynamic> _tokens = [];
  List<dynamic> _filteredTokens = [];
  bool _isLoading = true;
  bool _isConsuming = false;
  late Timer _clockTimer;
  final _searchController = TextEditingController();
  final PageController _pageController = PageController();

  @override
  void initState() {
    super.initState();
    _fetchTokens();
  }

  String _getCurrentDateTime() {
    return DateFormat('dd/MM/yyyy HH:mm:ss').format(DateTime.now());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Start the auto-refresh timer
    Timer.periodic(const Duration(seconds: 10), (timer) {
      if (mounted) {
        _fetchTokens();
      } else {
        timer.cancel();
      }
    });

    // Timer for the clock
    _clockTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (mounted) {
        setState(() {
          // This will just rebuild the clock widget
        });
      }
    });
  }



  Future<void> _fetchTokens() async {
    final user = AppState.currentUser;
    if (user == null) return;

    try {
      final response = await Supabase.instance.client.rpc(
        'get_tokens_dashboard',
        params: {'p_organization_id': user.organizationId},
      );

      if (mounted) {
        setState(() {
          _tokens = response == null ? [] : List<dynamic>.from(response as List);
          _searchQuery = ''; // Limpiamos el query del filtro
          _searchController.clear(); // Limpiamos el texto del campo de búsqueda
          _filteredTokens = List<dynamic>.from(_tokens); // Mostramos todos los tokens
          _isLoading = false;
        });
      }
    } catch (error) {
      print('Error fetching tokens: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar los tokens: $error')),
        );
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _consumeToken(String tokenCode, String residentUserId) async {
    setState(() {
      _isConsuming = true;
    });

    try {
      await Supabase.instance.client.rpc(
        'consume_token',
        params: {
          'p_token_code': tokenCode,
          'p_user_id': residentUserId, // ID del residente dueño del token
        },
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ingreso autorizado exitosamente.'),
            backgroundColor: Colors.green,
          ),
        );
        _fetchTokens(); // Refrescar la lista para ver el cambio de estado
      }
    } catch (error) {
      print('Error al consumir el token: $error');
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al autorizar ingreso: $error')));
    } finally {
      if (mounted) {
        setState(() {
          _isConsuming = false;
        });
      }
    }
  }
   List<dynamic> _filterTokens(String query) {
    if (query.isEmpty) {
      return List<dynamic>.from(_tokens);
    } else {
      return _tokens.where((token) {
        final tokenCode = token['token_code']?.toString().toLowerCase() ?? '';
        final searchQueryLower = query.toLowerCase();
        return tokenCode.contains(searchQueryLower);
      }).toList();
    }
  }
  void _onSearchChanged(String query) {
    setState(() {
      _searchQuery = query;
      _filteredTokens = _filterTokens(query);});}

  String _getSemaforoColor(String? semaforo) {
    switch (semaforo) {
      case 'rojo':
        return 'Rojo';
      case 'amarillo':
        return 'Amarillo';
      case 'verde':
        return 'Verde';
      default:
        return 'Desconocido';
    }
  }

    Color _getCardColor(String? semaforo) {
    switch (semaforo) {
      case 'rojo':
        return Colors.red.shade100;
      case 'amarillo':
        return Colors.yellow.shade100;
      case 'verde':
        return Colors.green.shade100;
      default:
        return Colors.grey.shade100; // Default color if status is unknown
    }
  }


  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack( // Usamos Stack para poner el logo de fondo
        children: [
          Center(
            child: Opacity(
              opacity: 0.1, // Opacidad del logo
              child: Image.asset('assets/logo.png', fit: BoxFit.contain),
            ),
          ),
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _tokens.isEmpty
                  ? const Center(child: Text('No hay tokens activos'))
                  : Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1000), // Limita el ancho de la barra superior
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    Text(
                                      _getCurrentDateTime(),
                                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                                    ),
                                    const SizedBox(width: 20),
                                    Expanded(
                                      child: TextField(
                                        controller: _searchController, // Usamos el controller
                                        decoration: InputDecoration(
                                          hintText: 'Buscar número de token...',
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(25.0),
                                            borderSide: BorderSide.none,
                                          ),
                                          filled: true,
                                          fillColor: Colors.grey.withOpacity(0.2), // Fondo translúcido
                                          prefixIcon: const Icon(Icons.search),
                                          isDense: true,
                                        ),
                                        onChanged: _onSearchChanged,
                                      ),
                                    ),
                                    const SizedBox(width: 20),
                                    Tooltip(
                                      message: "Disponible en el Plan Standard",
                                      child: ElevatedButton(
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.blue.withOpacity(0.5), // Botón translúcido
                                        ),
                                        onPressed: null,
                                        child: const Text("Token para eventos (Plan Standard)"),
                                      ),
                                    ),
                                  ],
                                  ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Expanded(
                            child: _TokensPagedView(tokens: _filteredTokens, buildTokenCard: _buildTokenCard),
                          ),
                        ],
                      ),
                    ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _clockTimer.cancel(); // Detiene el timer del reloj para evitar fugas de memoria
    _searchController.dispose(); // Limpiamos el controller del buscador
    _pageController.dispose();
    super.dispose();
  }

  Widget _buildTokenCard(dynamic token) {
    final cardColor = _getCardColor(token['semaforo']);
    return Card(
      elevation: 4,
      color: cardColor,
      child: Padding(
        padding: const EdgeInsets.all(12.0),
        child: SingleChildScrollView( // Envuelve el contenido en un SingleChildScrollView
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Text(
                  token['token_code'] ?? 'N/A',
                  textAlign: TextAlign.center,
                  style:
                      const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                ),
              ),
              Text('Tipo: ${token['token_type'] ?? 'N/A'}', style: const TextStyle(fontSize: 16)),
              Text('Estado: ${token['status'] ?? 'N/A'}', style: const TextStyle(fontSize: 16)),
              Text(
                  'Usos: ${token['used_accesses'] ?? 0} / ${token['max_accesses'] ?? 0}', style: const TextStyle(fontSize: 16)),
              Text('Restante: ${token['remaining'] ?? 'N/A'}', style: const TextStyle(fontSize: 16)),
              Text('Expira en: ${token['expires_at'] != null ? DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(token['expires_at'])) : 'N/A'}',style: const TextStyle(fontSize: 16)),
              Text('Residente: ${token['resident_name'] ?? 'N/A'}', style: const TextStyle(fontSize: 16)),
              Text('Ubicación: ${token['location_path']?['path_text'] ?? token['location_name'] ?? 'N/A'}', style: const TextStyle(fontSize: 16)),
              const SizedBox(height: 8),
              if (token['token_type'] == 'evento')
               _buildEventGuestList(token), // Pasamos el token completo
              if (token['token_type'] != 'evento')
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Invitado: ${token['guest_list']?['guest_name'] ?? 'N/A'}'),
                    if (token['guest_list']?['guest_id'] != null)
                      Text('ID Invitado: ${token['guest_list']['guest_id']}'),
                  ],
                ),
              const SizedBox(height: 16), // Espacio antes del botón
              Align(
                alignment: Alignment.bottomRight,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.withOpacity(0.7), // Botón translúcido
                  ),
                  onPressed: _isConsuming || token['token_type'] == 'evento' ? null : () {
                    final tokenCode = token['token_code'] as String;                    
                    final residentUserId = token['user_id'] as String;
                    _consumeToken(tokenCode, residentUserId);
                  },
                  child: _isConsuming 
                      ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Registrar Ingreso'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEventGuestList(dynamic tokenData) {
    final guestList = tokenData['guest_list'];
    if (guestList == null || guestList is! List) {
      return const Text('No hay invitados para este evento.');
    }
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Lista de Invitados:',
            style: TextStyle(fontWeight: FontWeight.bold)),
        DataTable(
          columnSpacing: 20,
          columns: const [
            DataColumn(label: Text('Nombre')),
            DataColumn(label: Text('Usado')),
            DataColumn(label: Text('Acción')),
          ],
          rows: guestList.map<DataRow>((guest) {
            return DataRow(cells: [
              DataCell(Text(guest['guest_name'] ?? 'N/A')),
              DataCell(Text(guest['used']?.toString() ?? 'false')),
              DataCell(
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.blue.withOpacity(0.7), // Botón translúcido
                  ),
                  onPressed: _isConsuming || (guest['used'] == true) ? null : () {
                    final tokenCode = guest['token_code'] as String;
                    final residentUserId = tokenData['user_id'] as String;
                    _consumeToken(tokenCode, residentUserId);
                  },
                  child: _isConsuming 
                      ? const SizedBox(height: 15, width: 15, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Registrar'),
                ),
              ),
            ]);
          }).toList(),
        ),
      ],
    );
  }

  Color _getSemaforoTextColor(String? semaforo) {
    switch (semaforo) {
      case 'rojo':
        return Colors.red;
      case 'amarillo':
        return Colors.orange;
      case 'verde':
        return Colors.green;
      default:
        return Colors.black;
    }
  }
}

class _TokensPagedView extends StatefulWidget {
  final List<dynamic> tokens;
  final Widget Function(dynamic) buildTokenCard;

  const _TokensPagedView({
    required this.tokens,
    required this.buildTokenCard,
  });

  @override
  State<_TokensPagedView> createState() => _TokensPagedViewState();
}

class _TokensPagedViewState extends State<_TokensPagedView> {
  final PageController _pageController = PageController();
  int _currentPage = 0;
  int _itemsPerPage = 1; // Default a 1, se calculará dinámicamente

  @override
  void initState() {
    super.initState();
    _pageController.addListener(() {
      if (_pageController.page != null && _pageController.page!.round() != _currentPage) {
        setState(() {
          _currentPage = _pageController.page!.round();
        });
      }
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.tokens.isEmpty) {
      return const Center(child: Text('No se encontraron tokens con ese criterio.'));
    }

    // --- AJUSTE AQUÍ ---
    // Define cuántas tarjetas quieres que aparezcan en cada página.
    const int itemsPerPage = 12;
    // --- FIN DEL AJUSTE ---

    final pageCount = (widget.tokens.length / itemsPerPage).ceil();

    return Column(
      children: [
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            itemCount: pageCount,
            itemBuilder: (context, pageIndex) {
              final startIndex = pageIndex * itemsPerPage;
              final endIndex = (startIndex + itemsPerPage > widget.tokens.length)
                  ? widget.tokens.length
                  : startIndex + itemsPerPage;
              final pageTokens = widget.tokens.sublist(startIndex, endIndex);

              return GridView.builder(
                padding: const EdgeInsets.all(8),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 350, // Ancho máximo de la tarjeta
                  childAspectRatio: 0.9,   // Proporción ancho/alto. Aumenta para hacerlas más "chatas".
                  crossAxisSpacing: 20,
                  mainAxisSpacing: 20,
                ),
                itemCount: pageTokens.length,
                itemBuilder: (context, index) => widget.buildTokenCard(pageTokens[index]),
              );
            },
          ),
        ),
        if (pageCount > 1)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(icon: const Icon(Icons.arrow_back_ios), onPressed: _currentPage > 0 ? () => _pageController.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.ease) : null),
              Text('Página ${_currentPage + 1} de $pageCount'),
              IconButton(icon: const Icon(Icons.arrow_forward_ios), onPressed: _currentPage < pageCount - 1 ? () => _pageController.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.ease) : null),
            ],
          ),
      ],
    );
  }
}
