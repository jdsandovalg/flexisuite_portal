import 'package:flutter/material.dart';
import 'dart:async';
import 'package:intl/intl.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:provider/provider.dart';

import '../models/app_state.dart';
import '../providers/i18n_provider.dart';
import '../services/notification_service.dart';

class DashboardSecurityTokens extends StatefulWidget {
  const DashboardSecurityTokens({super.key});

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
  Timer? _refreshTimer;
  
  // Constante para el tamaño de la fuente en las tarjetas.
  static const double _cardFontSize = 14.0;
  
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
    // Cancelar timer anterior si existe
    _refreshTimer?.cancel();
    
    // Start the auto-refresh timer
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (timer) {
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
        params: {
          'p_organization_id': user.organizationId,
        },
      );

      if (mounted) {
        setState(() {
          _tokens = response == null ? [] : List<dynamic>.from(response as List);
          _filteredTokens = _filterTokens(_searchQuery);
          _isLoading = false;
        });
      }
    } catch (error) {
      print('Error fetching tokens: $error');
      if (mounted) {
        final i18n = Provider.of<I18nProvider>(context, listen: false);
        NotificationService.showError(i18n.t('dashboard.securityTokens.errors.loadFailed'));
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
          'p_accesses_to_consume': 1,
          'p_token_code': tokenCode,
          'p_user_id': residentUserId,
        },
      );

      if (mounted) {
        final i18n = Provider.of<I18nProvider>(context, listen: false);
        NotificationService.showSuccess(i18n.t('dashboard.securityTokens.success.entryRegistered'));
        _fetchTokens();
      }
    } catch (error) {
      print('Error al consumir el token: $error');
      if (mounted) {
        final i18n = Provider.of<I18nProvider>(context, listen: false);
        NotificationService.showError('${i18n.t('common.error')}: $error');
      }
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
      _filteredTokens = _filterTokens(query);
    });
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

  // Función para obtener un color intenso basado en el semáforo,
  // que se usará para el marco de la tarjeta y el borde izquierdo.
  Color _getSemaforoAccentColor(String? semaforo) {
    switch (semaforo) {
      case 'rojo':
        return Colors.red.shade700;
      case 'amarillo':
        return Colors.yellow.shade700;
      case 'verde':
        return Colors.green.shade700;
      case 'gris': // Para tokens inactivos o desconocidos
        return Colors.grey.shade700;
      default:
        return Colors.grey.shade700;
    }
  }

  @override
  Widget build(BuildContext context) {
    final i18n = Provider.of<I18nProvider>(context);
    
    return Scaffold(
      body: Stack(
        children: [
          Center(
            child: Opacity(
              opacity: 0.1,
              child: Image.asset('assets/logo.png', fit: BoxFit.contain),
            ),
          ),
          _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _tokens.isEmpty
                  ? Center(child: Text(i18n.t('dashboard.securityTokens.noTokens')))
                  : Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        children: [
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 1000),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 8.0),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.center,
                                  children: [
                                    // Fecha y hora actual
                                    RichText(
                                      text: TextSpan(
                                        style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: Colors.black87,
                                        ),
                                        children: [
                                          TextSpan(text: '${i18n.t('common.date')} ${i18n.t('common.time')}: '),
                                          TextSpan(
                                            text: _getCurrentDateTime(),
                                            style: const TextStyle(
                                              fontWeight: FontWeight.normal,
                                              color: Colors.black54,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 20),
                                    Expanded(
                                      child: TextField(
                                        controller: _searchController,
                                        decoration: InputDecoration(
                                          hintText: i18n.t('common.search'),
                                          border: OutlineInputBorder(
                                            borderRadius: BorderRadius.circular(
                                              25.0,
                                            ),
                                            borderSide: BorderSide.none,
                                          ),
                                          filled: true,
                                          fillColor: Colors.grey.withOpacity(0.2),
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
                                          backgroundColor: Colors.blue.withOpacity(0.5),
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
                            child: _TokensPagedView(
                              tokens: _filteredTokens, 
                              buildTokenCard: (token) => _buildTokenCard(token, i18n),
                            ),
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
    _refreshTimer?.cancel();
    _clockTimer.cancel();
    _searchController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  // Helper para formatear la dirección, mostrando desde el 3er nivel
  String _formatLocation(String? fullPath) {
    if (fullPath == null || fullPath.isEmpty) return 'N/A';
    
    final parts = fullPath.split('/');
    // Si tiene más de 2 niveles (País/Estado/...), mostrar desde el 3ro
    if (parts.length > 2) {
      return parts.skip(2).join(' / ');
    }
    return fullPath;
  }

  Widget _buildTokenCard(dynamic token, I18nProvider i18n) {
    final cardBackgroundColor = _getCardColor(token['semaforo']);
    final cardAccentColor = _getSemaforoAccentColor(token['semaforo']);
    
    return Card(
      elevation: 6,
      color: cardBackgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cardAccentColor.withOpacity(0.3), width: 1.5),
      ),
      margin: const EdgeInsets.all(8.0),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border(
            left: BorderSide(
              color: cardAccentColor,
              width: 8.0,
            ),
          ),
        ),
        child: Column(
          children: [
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
              // Sección 1: Código del Token - Más prominente
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 16.0),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(8),
                  boxShadow: [
                    BoxShadow(
                      color: cardAccentColor.withOpacity(0.2),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      token['token_code'] ?? 'N/A',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.bold,
                        letterSpacing: 4,
                        color: cardAccentColor,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _getIconForTokenType(token['token_type']),
                          size: 18,
                          color: cardAccentColor,
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: cardAccentColor.withOpacity(0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            token['token_type'] ?? 'N/A',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: cardAccentColor,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Sección 2: Información del Invitado
              Container(
                padding: const EdgeInsets.all(12.0),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.person, size: 16, color: Colors.black54),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            token['guest_list']?['guest_name'] ?? 'N/A',
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.badge, size: 16, color: Colors.black54),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            token['guest_list']?['guest_id'] ?? 'N/A',
                            style: const TextStyle(
                              fontSize: 13,
                              color: Colors.black54,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Sección 3: Detalles del Token
              Container(
                padding: const EdgeInsets.all(12.0),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                    _buildDetailRow('Estado', token['status'] ?? 'N/A'),
                    _buildDetailRow('Usos', '${token['used_accesses'] ?? 0} / ${token['max_accesses'] ?? 0}'),
                    _buildDetailRow('Restante', (token['remaining'] ?? 'N/A').toString()),
                    const Divider(height: 8, thickness: 1),
                    _buildDetailRow(
                      'Expira',
                      token['expires_at'] != null 
                        ? DateFormat('dd/MM/yyyy HH:mm').format(DateTime.parse(token['expires_at'])) 
                        : 'N/A',
                      isBold: true,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 12),

              // Sección 4: Información del Residente
              Container(
                padding: const EdgeInsets.all(10.0),
                decoration: BoxDecoration(
                  color: Colors.black.withOpacity(0.03),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.black.withOpacity(0.05)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.home, size: 14, color: Colors.black45),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${token['first_name'] ?? 'N/A'} ${token['last_name'] ?? 'N/A'}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatLocation(token['full_location']?['path_text']),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 11,
                        color: Colors.black54,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Botón de acción
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: cardAccentColor,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    elevation: 2,
                  ),
                  onPressed: _isConsuming
                      ? null
                      : () {
                          final tokenCode = token['token_code'] as String;
                          final residentUserId = token['user_id'] as String;
                          _consumeToken(tokenCode, residentUserId);
                        },
                  icon: _isConsuming
                      ? const SizedBox(
                          height: 16,
                          width: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline, size: 20),
                  label: Text(
                    _isConsuming ? i18n.t('common.loading') : i18n.t('dashboard.securityTokens.registerEntry'),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
              
              const SizedBox(height: 8), // Espacio equilibrado al final
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Helper para construir las filas de detalles en formato de dos columnas
  Widget _buildDetailRow(String label, String value, {bool isBold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.0), // Espaciado vertical más compacto
      child: Row(
        children: [
          Expanded(
            flex: 2, // La etiqueta ocupa un poco más de espacio
            child: Text(
              '$label:',
              style: TextStyle(fontSize: _cardFontSize, fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            flex: 3, // El valor ocupa el resto del espacio
            child: Text(
              value, 
              style: TextStyle(
                fontSize: _cardFontSize,
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Función para obtener el ícono correspondiente al tipo de token
  IconData _getIconForTokenType(String? tokenType) {
    switch (tokenType?.toLowerCase()) {
      case 'individual':
        return Icons.person_outline;
      case 'airbnb':
        return Icons.house_outlined;
      case 'recurrente':
        return Icons.event_repeat_outlined;
      case 'eventos':
        return Icons.groups_outlined;
      case 'servicios básicos':
        return Icons.build_outlined;
      default:
        return Icons.vpn_key_outlined;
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

    const int itemsPerPage = 12;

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
                  childAspectRatio: 0.62,  // Proporción ancho/alto - Tarjetas más altas para mostrar todo el contenido
                  crossAxisSpacing: 20,
                  mainAxisSpacing: 16, // Separación vertical adecuada entre tarjetas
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
