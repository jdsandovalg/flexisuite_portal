import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui' as ui;
import 'package:intl/intl.dart';
import '../models/app_state.dart'; // Assuming AppState.currentUser and organizationId are available

class ParameterManagementScreen extends StatefulWidget {
  const ParameterManagementScreen({Key? key}) : super(key: key);

  @override
  State<ParameterManagementScreen> createState() => _ParameterManagementScreenState();
}

class _ParameterManagementScreenState extends State<ParameterManagementScreen> {
  bool _isLoading = true;
  List<Map<String, dynamic>> _masterParameters = [];
  List<Map<String, dynamic>> _organizations = [];

  // State for the left panel (Master Parameters)
  String? _selectedMasterParamId;
  String? _selectedMasterParamKey;
  String? _selectedMasterParamDescription;

  String? _selectedOrgId;
  String? _selectedOrgName;

  List<Map<String, dynamic>> _detailData = []; // Data for the right-side detail panel

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  Future<void> _loadInitialData() async {
    setState(() => _isLoading = true);
    try {
      await Future.wait([
        _fetchMasterParameters(),
        _fetchOrganizations(),
      ]);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar datos iniciales: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _fetchMasterParameters() async {
    try {
      final response = await Supabase.instance.client.rpc(
        'manage_master_parameters',
        params: {'p_action': 'list'},
      );
      if (mounted) {
        setState(() {
          _masterParameters = List<Map<String, dynamic>>.from(response);
        });
      }
    } catch (error) {
      print('Error fetching master parameters: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar parámetros maestros: $error')),
        );
      }
    }
  }

  Future<void> _fetchOrganizations() async {
    try {
      final response = await Supabase.instance.client.rpc(
        'get_organizations',
      );
      if (mounted) {
        setState(() {
          _organizations = List<Map<String, dynamic>>.from(response);
        });
      }
    } catch (error) {
      print('Error fetching organizations: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar organizaciones: $error')),
        );
      }
    }
  }

  Future<void> _fetchDetailData() async {
    setState(() {
      _isLoading = true;
      _detailData = []; // Clear previous data
    });

    try {
      if (_selectedMasterParamId != null) {
        // Parameter Mode: Use the new 'list_by_param' action.
        final response = await Supabase.instance.client.rpc(
          'manage_org_parameters',
          params: {
            'p_action': 'list_by_param',
            'p_parameter_id': _selectedMasterParamId,
          },
        );
        final orgParamValues = List<Map<String, dynamic>>.from(response);
        if (mounted) {
          setState(() {
            _detailData = orgParamValues;
          });
        }
      } else if (_selectedOrgId != null) {
        // Organization Mode: Show all parameters for the selected organization
        final response = await Supabase.instance.client.rpc(
          'manage_org_parameters',
          params: {
            'p_action': 'list',
            'p_org_id': _selectedOrgId,
          },
        );
        if (mounted) {
          setState(() {
            // The 'list' action now returns all necessary data.
            final orgParams = List<Map<String, dynamic>>.from(response);
            _detailData = orgParams;
          });
        }
      }
    } catch (error) {
      print('Error fetching detail data: $error');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error al cargar detalles: $error')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _onMasterParameterSelected(String? paramId) async {
    setState(() {
      _selectedMasterParamId = paramId;
      _selectedOrgId = null; // Mutually exclusive selection
      _selectedOrgName = null;

      if (paramId != null) {
        final selectedParam = _masterParameters.firstWhere((p) => p['parameter_id'] == paramId);
        _selectedMasterParamKey = selectedParam['name'];
        _selectedMasterParamDescription = selectedParam['description'];
      } else {
        _selectedMasterParamKey = null;
        _selectedMasterParamDescription = null;
      }
    });
    await _fetchDetailData();
  }

  void _onOrganizationSelected(String? orgId) async {
    setState(() {
      _selectedOrgId = orgId;
      _selectedMasterParamId = null; // Mutually exclusive selection
      _selectedMasterParamKey = null;
      _selectedMasterParamDescription = null;

      if (orgId != null) {
        final selectedOrg = _organizations.firstWhere((o) => o['id'] == orgId);
        _selectedOrgName = selectedOrg['name'];
      } else {
        _selectedOrgName = null;
      }
    });
    await _fetchDetailData();
  }

  Future<void> _showMasterParameterForm({Map<String, dynamic>? param}) async {
    await showDialog(
      context: context,
      builder: (context) => MasterParameterEditDialog(
        param: param,
        onSave: () async {
          Navigator.of(context).pop();
          // Full reload to reflect changes everywhere, especially after the trigger runs
          await _loadInitialData();
        },
      ),
    );
  }

  Future<void> _showOrgParameterValueForm(Map<String, dynamic> itemData) async {
    await showDialog(
      context: context,
      builder: (context) => OrgParameterEditDialog(
        itemData: itemData,
        masterParameters: _masterParameters,
        onSave: () async {
          Navigator.of(context).pop();
          await _fetchDetailData(); // Refresh the detail panel after saving
        },
      ),
    );
  }

  // Helper to get the correct value to display from the multiple value_* columns.
  String _getDisplayValue(Map<String, dynamic> item) {
    return (item['value_boolean']?.toString() ??
            item['value_integer']?.toString() ??
            item['value_float']?.toString() ??
            item['value_text'] ??
            item['value_date']?.toString() ??
            item['value_json']?.toString()) ?? 'No establecido';
  }

  // Helper to check if an organization's parameter value is different from the master default.
  bool _isOverridden(Map<String, dynamic> orgParamData, Map<String, dynamic> masterParam) {
    // The RPC now always returns a value. We check 'created_at' to see if it's a custom value.
    if (orgParamData['created_at'] == null) return false;
    if (masterParam.isEmpty) return false; // Cannot compare without master

    final dataType = masterParam['data_type'];
    dynamic orgValue;
    dynamic masterValue;
  
    switch (dataType) {
      case 'boolean':
        orgValue = orgParamData['value_boolean'];
        masterValue = masterParam['default_value_boolean'];
        break;
      case 'integer':
        orgValue = orgParamData['value_integer'];
        masterValue = masterParam['default_value_integer'];
        break;
      case 'float':
        orgValue = orgParamData['value_float'];
        masterValue = masterParam['default_value_float'];
        break;
      case 'date':
        orgValue = orgParamData['value_date'];
        masterValue = masterParam['default_value_date'];
        break;
      case 'string':
        orgValue = orgParamData['value_text'];
        masterValue = masterParam['default_value_text'];
        break;
      case 'json':
        orgValue = orgParamData['value_json']?.toString();
        masterValue = masterParam['default_value_json']?.toString();
        break;
      default: // Should not happen
        return false;
    }
    return orgValue != masterValue;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gestión de Parámetros'),
        backgroundColor: Theme.of(context).colorScheme.primary,
        foregroundColor: Theme.of(context).colorScheme.onPrimary,
      ),
      body: _isLoading && _masterParameters.isEmpty && _organizations.isEmpty
          ? const Center(child: CircularProgressIndicator())
          : Row(
              children: [
                // 1. Parámetros Maestros (Izquierda)
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Parámetros Maestros',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            ElevatedButton.icon(
                              onPressed: () => _showMasterParameterForm(),
                              icon: const Icon(Icons.add),
                              label: const Text('Nuevo'),
                            ),
                          ],
                        ),
                      ),
                      const Divider(),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _masterParameters.length,
                          itemBuilder: (context, index) {
                            final param = _masterParameters[index];
                            return RadioListTile<String>(
                              isThreeLine: true,
                              title: RichText(
                                text: TextSpan(
                                  style: Theme.of(context).textTheme.titleMedium,
                                  children: [
                                    TextSpan(text: '${param['name'] ?? 'Sin nombre'} '),
                                    TextSpan(
                                        text: '(${param['parameter_id'] ?? 'S/C'})',
                                        style: const TextStyle(fontWeight: FontWeight.normal, color: Colors.grey)),
                                  ],
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(param['description'] ?? 'Sin descripción'),
                                  Text(
                                    'Tipo: ${param['data_type'] ?? 'N/A'} | Por defecto: ' +
                                    (_getDisplayValue({
                                      'value_boolean': param['default_value_boolean'],
                                      'value_integer': param['default_value_integer'],
                                      'value_float': param['default_value_float'],
                                      'value_text': param['default_value_text'],
                                      'value_date': param['default_value_date'],
                                      'value_json': param['default_value_json'],
                                    })),
                                    style: const TextStyle(fontStyle: FontStyle.italic, color: Colors.grey),
                                  ),
                                ],
                              ),
                              value: param['parameter_id'],
                              groupValue: _selectedMasterParamId,
                              onChanged: _onMasterParameterSelected,
                              secondary: IconButton(
                                icon: const Icon(Icons.edit),
                                onPressed: () => _showMasterParameterForm(param: param),
                                tooltip: 'Editar Parámetro Maestro',
                              ),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),

                // 2. Organizaciones (Centro)
                Expanded(
                  flex: 2,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Text(
                          'Organizaciones',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                      const Divider(),
                      Expanded(
                        child: ListView.builder(
                          itemCount: _organizations.length,
                          itemBuilder: (context, index) {
                            final org = _organizations[index];
                            return RadioListTile<String>(
                              title: Text(org['name']),
                              value: org['id'],
                              groupValue: _selectedOrgId,
                              onChanged: _onOrganizationSelected,
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                const VerticalDivider(width: 1),

                // 3. Detalle Dinámico (Derecha)
                Expanded(
                  flex: 3,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(8.0),
                        child: Text(
                          _selectedMasterParamId != null
                              ? 'Detalle: Parámetro "${_selectedMasterParamKey ?? ''}"'
                              : _selectedOrgId != null
                                  ? 'Detalle: Organización "${_selectedOrgName ?? ''}"'
                                  : 'Seleccione un parámetro o una organización',
                          style: Theme.of(context).textTheme.titleMedium,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      const Divider(),
                      Expanded(
                        child: _isLoading
                            ? const Center(child: CircularProgressIndicator())
                            : _detailData.isEmpty
                                ? Center(
                                    child: Text(
                                      _selectedMasterParamId != null || _selectedOrgId != null
                                          ? 'No hay datos disponibles para la selección.'
                                          : 'Seleccione un parámetro maestro o una organización para ver los detalles.',
                                      textAlign: TextAlign.center,
                                    ),
                                  )
                                : ListView.builder(
                                    itemCount: _detailData.length,
                                    itemBuilder: (context, index) {
                                      final item = _detailData[index];
                                      if (_selectedMasterParamId != null) {
                                        // The master parameter is now part of the item from the RPC call
                                        final masterParam = _masterParameters.firstWhere(
                                          (mp) => mp['parameter_id'] == _selectedMasterParamId,
                                          orElse: () => {},
                                        );
                                        final bool isOverridden = _isOverridden(item, masterParam);

                                        // Parameter Mode: Display orgs and their value for the selected param.
                                        return ListTile(
                                          title: Text(item['name'] ?? 'N/A'),
                                          subtitle: RichText(
                                            text: TextSpan(
                                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).textTheme.bodySmall?.color),
                                              children: [
                                                WidgetSpan(
                                                  child: Icon(
                                                    isOverridden ? Icons.drive_file_rename_outline : Icons.check_circle_outline,
                                                    color: isOverridden ? Colors.blueAccent : Colors.green,
                                                    size: 16,
                                                  ),
                                                  alignment: ui.PlaceholderAlignment.middle,
                                                ),
                                                const TextSpan(text: ' Valor: '),
                                                TextSpan(text: _getDisplayValue(item), style: const TextStyle(fontStyle: FontStyle.italic)),
                                              ],
                                            ),
                                          ),
                                          trailing: IconButton(
                                            icon: const Icon(Icons.edit),
                                            onPressed: () => _showOrgParameterValueForm({
                                              ...item,
                                              'org_id': item['org_id'], // Ensure org_id is passed
                                              'param_key': _selectedMasterParamKey, // Pass extra info to dialog
                                            }),
                                            tooltip: 'Editar valor para esta organización',
                                          ),
                                        );
                                      } else if (_selectedOrgId != null) {
                                        // Organization Mode: Display params and their values for the selected org.
                                        // When in Org mode, the master data is inside the 'item' from the RPC
                                        final bool isOverridden = _isOverridden(
                                          item,
                                          item, // Pass item itself as it contains default_value_* fields
                                        );

                                        return ListTile(
                                          title: RichText(
                                            text: TextSpan(
                                              style: Theme.of(context).textTheme.titleMedium,
                                              children: [
                                                TextSpan(text: '${item['name'] ?? 'Sin nombre'} '),
                                                TextSpan(
                                                    text: '(${item['parameter_id'] ?? 'S/C'})',
                                                    style: const TextStyle(fontWeight: FontWeight.normal, color: Colors.grey)),
                                              ],
                                            ),
                                          ),
                                          subtitle: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(item['description'] ?? 'Sin descripción'),
                                              RichText(
                                                text: TextSpan(
                                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).textTheme.bodySmall?.color),
                                                  children: [
                                                    WidgetSpan(
                                                      child: Icon(
                                                        isOverridden ? Icons.drive_file_rename_outline : Icons.check_circle_outline,
                                                        color: isOverridden ? Colors.blueAccent : Colors.green,
                                                        size: 16,
                                                      ),
                                                      alignment: ui.PlaceholderAlignment.middle,
                                                    ),
                                                    const TextSpan(text: ' Valor: '),
                                                    TextSpan(text: _getDisplayValue(item), style: const TextStyle(fontStyle: FontStyle.italic)),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          isThreeLine: true,
                                          trailing: IconButton(
                                            icon: const Icon(Icons.edit),
                                            onPressed: () => _showOrgParameterValueForm({
                                              ...item,
                                              'org_id': _selectedOrgId, // Pass extra info to dialog
                                              'org_name': _selectedOrgName,
                                              'param_key': item['parameter_id'],
                                            }),
                                            tooltip: 'Editar valor para este parámetro',
                                          ),
                                        );
                                      }
                                      return const SizedBox.shrink(); // Should not happen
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

class MasterParameterEditDialog extends StatefulWidget {
  final Map<String, dynamic>? param;
  final VoidCallback onSave;

  const MasterParameterEditDialog({Key? key, this.param, required this.onSave}) : super(key: key);

  @override
  State<MasterParameterEditDialog> createState() => _MasterParameterEditDialogState();
}

class _MasterParameterEditDialogState extends State<MasterParameterEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late bool _isUpdate;

  // Controllers
  final _idController = TextEditingController();
  final _nameController = TextEditingController();
  final _descriptionController = TextEditingController();
  final _defaultValueController = TextEditingController();

  // State
  String? _dataType;
  bool _boolValue = false;
  DateTime? _dateValue;

  final List<String> _dataTypes = ['string', 'integer', 'float', 'boolean', 'date', 'json'];

  @override
  void initState() {
    super.initState();
    _isUpdate = widget.param != null;
    if (_isUpdate) {
      final p = widget.param!;
      _idController.text = p['parameter_id'] ?? '';
      _nameController.text = p['name'] ?? '';
      _descriptionController.text = p['description'] ?? '';
      _dataType = p['data_type'];
      // Initialize default value fields based on existing data
      _initializeDefaultValue(p);
    }
  }

  void _initializeDefaultValue(Map<String, dynamic> data) {
    switch (_dataType) {
      case 'boolean':
        _boolValue = data['default_value_boolean'] ?? false;
        break;
      case 'date':
        if (data['default_value_date'] != null) {
          _dateValue = DateTime.tryParse(data['default_value_date']);
          _defaultValueController.text = _dateValue != null ? DateFormat('yyyy-MM-dd').format(_dateValue!) : '';
        }
        break;
      default:
        _defaultValueController.text = (data['default_value_integer']?.toString() ??
            data['default_value_float']?.toString() ??
            data['default_value_text'] ??
            data['default_value_json']?.toString()) ?? '';
    }
  }

  Widget _buildDefaultValueField() {
    if (_dataType == null) return const SizedBox.shrink();

    switch (_dataType) {
      case 'boolean':
        return SwitchListTile(
          title: const Text('Valor por Defecto'),
          value: _boolValue,
          onChanged: (val) => setState(() => _boolValue = val),
        );
      case 'date':
        return TextFormField(
          controller: _defaultValueController,
          readOnly: true,
          decoration: const InputDecoration(labelText: 'Valor por Defecto', suffixIcon: Icon(Icons.calendar_today)),
          onTap: () async {
            final pickedDate = await showDatePicker(
              context: context,
              initialDate: _dateValue ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (pickedDate != null) {
              setState(() {
                _dateValue = pickedDate;
                _defaultValueController.text = DateFormat('yyyy-MM-dd').format(pickedDate);
              });
            }
          },
        );
      case 'integer':
        return TextFormField(
          controller: _defaultValueController,
          decoration: const InputDecoration(labelText: 'Valor por Defecto'),
          keyboardType: TextInputType.number,
        );
      case 'float':
        return TextFormField(
          controller: _defaultValueController,
          decoration: const InputDecoration(labelText: 'Valor por Defecto'),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
        );
      default: // string, json
        return TextFormField(
          controller: _defaultValueController,
          decoration: const InputDecoration(labelText: 'Valor por Defecto'),
          maxLines: _dataType == 'json' ? 5 : 1,
        );
    }
  }

  Future<void> _saveMasterParameter() async {
    if (!_formKey.currentState!.validate()) return;

    final params = {
      'p_action': _isUpdate ? 'update' : 'insert',
      'p_parameter_id': _idController.text,
      'p_name': _nameController.text,
      'p_description': _descriptionController.text,
      'p_data_type': _dataType,
      'p_default_value_boolean': _dataType == 'boolean' ? _boolValue : null,
      'p_default_value_integer': _dataType == 'integer' ? int.tryParse(_defaultValueController.text) : null,
      'p_default_value_float': _dataType == 'float' ? double.tryParse(_defaultValueController.text) : null,
      'p_default_value_text': _dataType == 'string' ? _defaultValueController.text : null,
      'p_default_value_date': _dataType == 'date' ? _dateValue?.toIso8601String() : null,
      'p_default_value_json': _dataType == 'json' ? _defaultValueController.text : null,
    };

    try {
      await Supabase.instance.client.rpc('manage_master_parameters', params: params);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Parámetro maestro ${_isUpdate ? 'actualizado' : 'creado'}.'), backgroundColor: Colors.green),
        );
        widget.onSave();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $error'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(_isUpdate ? 'Editar Parámetro Maestro' : 'Crear Parámetro Maestro'),
      content: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(controller: _idController, decoration: const InputDecoration(labelText: 'Clave (ID)'), readOnly: _isUpdate, validator: (v) => v!.isEmpty ? 'Requerido' : null),
              const SizedBox(height: 12),
              TextFormField(controller: _nameController, decoration: const InputDecoration(labelText: 'Nombre'), validator: (v) => v!.isEmpty ? 'Requerido' : null),
              const SizedBox(height: 12),
              TextFormField(controller: _descriptionController, decoration: const InputDecoration(labelText: 'Descripción')),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _dataType,
                decoration: const InputDecoration(labelText: 'Tipo de Dato'),
                items: _dataTypes.map((type) => DropdownMenuItem(value: type, child: Text(type))).toList(),
                onChanged: _isUpdate ? null : (val) => setState(() => _dataType = val), // Cannot change type on update
                validator: (v) => v == null ? 'Requerido' : null,
              ),
              const SizedBox(height: 16),
              _buildDefaultValueField(),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        ElevatedButton(onPressed: _saveMasterParameter, child: Text(_isUpdate ? 'Guardar' : 'Crear')),
      ],
    );
  }
}

class OrgParameterEditDialog extends StatefulWidget {
  final Map<String, dynamic> itemData;
  final List<Map<String, dynamic>> masterParameters;
  final VoidCallback onSave;

  const OrgParameterEditDialog({
    Key? key,
    required this.itemData,
    required this.masterParameters,
    required this.onSave,
  }) : super(key: key);

  @override
  State<OrgParameterEditDialog> createState() => _OrgParameterEditDialogState();
}

class _OrgParameterEditDialogState extends State<OrgParameterEditDialog> {
  final _formKey = GlobalKey<FormState>();
  late String _dataType;
  
  // Controllers and state for different data types
  final _textController = TextEditingController();
  bool _boolValue = false;
  DateTime? _dateValue;

  @override
  void initState() {
    super.initState();
    // Correctly find the master parameter to determine the data type.
    final masterParam = widget.masterParameters.firstWhere(
      (p) => p['parameter_id'] == widget.itemData['parameter_id'],
      // Provide a fallback empty map if not found, though it shouldn't happen in normal flow.
      orElse: () => {},
    );
    // Use the data_type from the found master parameter.
    _dataType = masterParam['data_type'] as String? ?? 'string';

    // Initialize controllers with existing values
    switch (_dataType) {
      case 'boolean':
        _boolValue = widget.itemData['value_boolean'] ?? false;
        break;
      case 'date':
        if (widget.itemData['value_date'] != null) {
          _dateValue = DateTime.tryParse(widget.itemData['value_date']);
          _textController.text = _dateValue != null ? DateFormat('yyyy-MM-dd').format(_dateValue!) : '';
        }
        break;
      default: // integer, float, string, json
        _textController.text = (widget.itemData['value_integer']?.toString() ??
            widget.itemData['value_float']?.toString() ??
            widget.itemData['value_text'] ??
            widget.itemData['value_json']?.toString()) ?? '';
    }
  }

  Widget _buildFormField() {
    switch (_dataType) {
      case 'boolean':
        return SwitchListTile(
          title: const Text('Valor'),
          value: _boolValue,
          onChanged: (val) => setState(() => _boolValue = val),
        );
      case 'date':
        return TextFormField(
          controller: _textController,
          readOnly: true,
          decoration: const InputDecoration(labelText: 'Valor', suffixIcon: Icon(Icons.calendar_today)),
          onTap: () async {
            final pickedDate = await showDatePicker(
              context: context,
              initialDate: _dateValue ?? DateTime.now(),
              firstDate: DateTime(2000),
              lastDate: DateTime(2100),
            );
            if (pickedDate != null) {
              setState(() {
                _dateValue = pickedDate;
                _textController.text = DateFormat('yyyy-MM-dd').format(pickedDate);
              });
            }
          },
          validator: (v) => _dateValue == null ? 'La fecha es obligatoria' : null,
        );
      case 'integer':
        return TextFormField(
          controller: _textController,
          decoration: const InputDecoration(labelText: 'Valor'),
          keyboardType: TextInputType.number,
          validator: (v) => (v == null || v.isEmpty || int.tryParse(v) == null) ? 'Debe ser un número entero' : null,
        );
      case 'float':
        return TextFormField(
          controller: _textController,
          decoration: const InputDecoration(labelText: 'Valor'),
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          validator: (v) => (v == null || v.isEmpty || double.tryParse(v) == null) ? 'Debe ser un número' : null,
        );
      default: // string, json
        return TextFormField(
          controller: _textController,
          decoration: const InputDecoration(labelText: 'Valor'),
          maxLines: _dataType == 'json' ? 5 : 1,
          validator: (v) => (v == null || v.isEmpty) ? 'El valor es obligatorio' : null,
        );
    }
  }

  Future<void> _saveValue() async {
    if (!_formKey.currentState!.validate()) return;

    final params = {
      'p_action': 'update',
      'p_org_id': widget.itemData['org_id'],
      'p_parameter_id': widget.itemData['parameter_id'],
      'p_value_boolean': _dataType == 'boolean' ? _boolValue : null,
      'p_value_integer': _dataType == 'integer' ? int.tryParse(_textController.text) : null,
      'p_value_float': _dataType == 'float' ? double.tryParse(_textController.text) : null,
      'p_value_text': _dataType == 'string' ? _textController.text : null,
      'p_value_date': _dataType == 'date' ? _dateValue?.toIso8601String() : null,
      'p_value_json': _dataType == 'json' ? _textController.text : null,
    };

    try {
      await Supabase.instance.client.rpc('manage_org_parameters', params: params);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Valor actualizado.'), backgroundColor: Colors.green),
        );
        widget.onSave();
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error: $error'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final paramKey = widget.itemData['param_key'] ?? 'N/A';
    final orgName = widget.itemData['name'] ?? widget.itemData['org_name'] ?? 'N/A';

    return AlertDialog(
      title: Text('Editar: $paramKey\nPara: $orgName', style: const TextStyle(fontSize: 16)),
      content: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Tipo de dato: $_dataType', style: const TextStyle(fontStyle: FontStyle.italic, color: Colors.grey)),
            const SizedBox(height: 16),
            _buildFormField(),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: _saveValue,
          child: const Text('Guardar'),
        ),
      ],
    );
  }
}