import 'dart:io';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'camera_screen.dart';
import 'historial_service.dart';
import 'pantalla_historial_chat.dart';
import 'login_screen.dart';

class PantallaPrincipal extends StatefulWidget {
  const PantallaPrincipal({super.key});

  @override
  State<PantallaPrincipal> createState() => _PantallaPrincipalState();
}

class _PantallaPrincipalState extends State<PantallaPrincipal> {
  int _indiceActual = 0;
  final HistorialService _historialService = HistorialService();
  List<MuestraHistorial> _muestras = [];
  bool _cargandoMuestras = true;

  @override
  void initState() {
    super.initState();
    _cargarMuestras();
  }

  Future<void> _cargarMuestras() async {
    final lista = await _historialService.obtenerHistorial();
    if (mounted) {
      setState(() {
        _muestras = lista;
        _cargandoMuestras = false;
      });
    }
  }

  String _obtenerCategoria(MuestraHistorial muestra) {
    final textoCompleto =
        '${muestra.titulo} ${muestra.mensajes.isNotEmpty ? muestra.mensajes.first['text'] : ''}'
            .toLowerCase();

    if (textoCompleto.contains('vegetal') ||
        textoCompleto.contains('planta') ||
        textoCompleto.contains('hoja') ||
        textoCompleto.contains('cebolla') ||
        textoCompleto.contains('cloroplasto') ||
        textoCompleto.contains('estoma') ||
        textoCompleto.contains('tallo') ||
        textoCompleto.contains('raíz') ||
        textoCompleto.contains('raiz') ||
        textoCompleto.contains('flor') ||
        textoCompleto.contains('botánica') ||
        textoCompleto.contains('botanica')) {
      return 'Botánica';
    }

    if (textoCompleto.contains('bacteria') ||
        textoCompleto.contains('protozoo') ||
        textoCompleto.contains('paramecio') ||
        textoCompleto.contains('ameba') ||
        textoCompleto.contains('microorganismo') ||
        textoCompleto.contains('microbio') ||
        textoCompleto.contains('alga') ||
        textoCompleto.contains('hongo') ||
        textoCompleto.contains('levadura') ||
        textoCompleto.contains('espora') ||
        textoCompleto.contains('microbiología') ||
        textoCompleto.contains('microbiologia')) {
      return 'Microbiología';
    }

    if (textoCompleto.contains('animal') ||
        textoCompleto.contains('sangre') ||
        textoCompleto.contains('epitelio') ||
        textoCompleto.contains('tejido') ||
        textoCompleto.contains('célula animal') ||
        textoCompleto.contains('celula animal') ||
        textoCompleto.contains('músculo') ||
        textoCompleto.contains('musculo') ||
        textoCompleto.contains('neurona') ||
        textoCompleto.contains('histología') ||
        textoCompleto.contains('histologia')) {
      return 'Histología';
    }

    if (textoCompleto.contains('cristal') ||
        textoCompleto.contains('mineral') ||
        textoCompleto.contains('sal') ||
        textoCompleto.contains('arena') ||
        textoCompleto.contains('roca') ||
        textoCompleto.contains('química') ||
        textoCompleto.contains('quimica')) {
      return 'Minerales';
    }

    if (muestra.esVideo) {
      return 'Organismos Vivos';
    }

    return 'Muestras Generales';
  }

  Map<String, List<MuestraHistorial>> _agruparPorCategorias() {
    final Map<String, List<MuestraHistorial>> grupos = {};
    for (final m in _muestras) {
      final cat = _obtenerCategoria(m);
      grupos.putIfAbsent(cat, () => []).add(m);
    }
    return grupos;
  }

  void _mostrarMuestrasDeCategoria(String categoria, List<MuestraHistorial> muestrasCat) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Muestras: $categoria (${muestrasCat.length})',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              const Divider(),
              Expanded(
                child: ListView.builder(
                  itemCount: muestrasCat.length,
                  itemBuilder: (context, index) {
                    final m = muestrasCat[index];
                    return ListTile(
                      leading: ClipRRect(
                        borderRadius: BorderRadius.circular(8),
                        child: SizedBox(
                          width: 50,
                          height: 50,
                          child: m.esVideo
                              ? Container(
                                  color: Colors.grey[800],
                                  child: const Icon(Icons.videocam, color: Colors.white, size: 24),
                                )
                              : Image.file(
                                  File(m.rutaArchivo),
                                  fit: BoxFit.cover,
                                  errorBuilder: (context, error, stackTrace) =>
                                      const Icon(Icons.broken_image),
                                ),
                        ),
                      ),
                      title: Text(m.titulo, maxLines: 1, overflow: TextOverflow.ellipsis),
                      subtitle: Text(m.fecha, style: const TextStyle(fontSize: 12)),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => PantallaHistorialChat(muestra: m),
                          ),
                        ).then((_) => _cargarMuestras());
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  ({IconData icono, MaterialColor color}) _obtenerInfoCategoria(String cat) {
    switch (cat) {
      case 'Botánica':
        return (icono: Icons.local_florist, color: Colors.green);
      case 'Microbiología':
        return (icono: Icons.coronavirus, color: Colors.teal);
      case 'Histología':
        return (icono: Icons.biotech, color: Colors.indigo);
      case 'Minerales':
        return (icono: Icons.diamond, color: Colors.amber);
      case 'Organismos Vivos':
        return (icono: Icons.play_circle_filled, color: Colors.deepPurple);
      default:
        return (icono: Icons.science, color: Colors.blue);
    }
  }

  Widget _construirCategoriaChip({
    required String titulo,
    required int cantidad,
    required IconData icono,
    required MaterialColor color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 130,
        margin: const EdgeInsets.only(right: 12),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: color[50],
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color[200]!),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icono, color: color[700], size: 28),
            const SizedBox(height: 6),
            Text(
              titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: color[900], fontWeight: FontWeight.bold, fontSize: 13),
            ),
            const SizedBox(height: 2),
            Text(
              '$cantidad ${cantidad == 1 ? "muestra" : "muestras"}',
              style: TextStyle(color: color[700], fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final usuario = FirebaseAuth.instance.currentUser;

    return Scaffold(
      backgroundColor: Colors.grey[100],
      appBar: AppBar(
        title: const Text(
          'Mi Laboratorio',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        foregroundColor: Colors.black87,
        elevation: 0,
        actions: [
          PopupMenuButton<String>(
            icon: usuario?.photoURL != null
                ? CircleAvatar(
                    radius: 16,
                    backgroundImage: NetworkImage(usuario!.photoURL!),
                  )
                : const Icon(Icons.account_circle, size: 28),
            onSelected: (value) async {
              if (value == 'logout') {
                await FirebaseAuth.instance.signOut();
                await GoogleSignIn().signOut();
                if (context.mounted) {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute(
                      builder: (context) => const LoginScreen(),
                    ),
                  );
                }
              }
            },
            itemBuilder: (context) => [
              if (usuario != null)
                PopupMenuItem(
                  enabled: false,
                  child: Text(
                    usuario.displayName ?? usuario.email ?? 'Usuario',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: Colors.black87,
                    ),
                  ),
                ),
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, color: Colors.red, size: 20),
                    SizedBox(width: 8),
                    Text('Cerrar sesión', style: TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(width: 8),
        ],
      ),
      
      // Contenido principal de la pantalla
      body: _cargandoMuestras
          ? const Center(child: CircularProgressIndicator())
          : _construirCuerpo(),

      // Botón flotante central para abrir la cámara
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          await Navigator.of(context).push(
            MaterialPageRoute(
              builder: (context) => const CameraScreen(),
            ),
          );
          _cargarMuestras();
        },
        backgroundColor: Colors.deepPurple,
        foregroundColor: Colors.white,
        elevation: 4,
        child: const Icon(Icons.document_scanner),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.centerDocked,

      // Barra de navegación inferior
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _indiceActual,
        onTap: (index) {
          setState(() {
            _indiceActual = index;
          });
          _cargarMuestras();
        },
        selectedItemColor: Colors.deepPurple,
        unselectedItemColor: Colors.grey,
        showUnselectedLabels: true,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.home_rounded),
            label: 'Inicio',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.science_rounded),
            label: 'Colección',
          ),
        ],
      ),
    );
  }

  // Método que construye el contenido según la pestaña seleccionada
  Widget _construirCuerpo() {
    if (_indiceActual == 1) {
      return _VistaColeccion(
        muestras: _muestras,
        onActualizar: _cargarMuestras,
      );
    }

    final usuario = FirebaseAuth.instance.currentUser;
    final nombre = usuario?.displayName != null && usuario!.displayName!.isNotEmpty
        ? usuario.displayName!.split(' ').first
        : 'Explorador';

    final categoriasRegistradas = _agruparPorCategorias();

    return RefreshIndicator(
      onRefresh: _cargarMuestras,
      child: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Text(
            'Hola, $nombre 👋',
            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 20),

          // SI NO HAY MUESTRAS: NO APARECE NADA DE CEBOLLA NI CATEGORÍAS POR DEFECTO
          if (_muestras.isNotEmpty) ...[
            const Text(
              'Última muestra analizada',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.black54),
            ),
            const SizedBox(height: 12),

            // Tarjeta REAL de la última muestra
            Card(
              elevation: 2,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (context) => PantallaHistorialChat(muestra: _muestras.first),
                    ),
                  );
                  _cargarMuestras();
                },
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      height: 180,
                      width: double.infinity,
                      child: _muestras.first.esVideo
                          ? Container(
                              color: Colors.black87,
                              child: const Center(
                                child: Icon(Icons.videocam, color: Colors.white, size: 64),
                              ),
                            )
                          : Image.file(
                              File(_muestras.first.rutaArchivo),
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) => Container(
                                color: Colors.grey[300],
                                child: const Icon(Icons.broken_image, size: 60, color: Colors.grey),
                              ),
                            ),
                    ),
                    Padding(
                      padding: const EdgeInsets.all(16.0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.deepPurple[50],
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              _obtenerCategoria(_muestras.first),
                              style: TextStyle(
                                color: Colors.deepPurple[800],
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _muestras.first.titulo,
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _muestras.first.fecha,
                            style: const TextStyle(color: Colors.black54, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 24),

            // CATEGORÍAS REGISTRADAS POR LA IA (solo las que existen en las muestras reales)
            if (categoriasRegistradas.isNotEmpty) ...[
              const Text(
                'Categorías registradas por la IA',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 95,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: categoriasRegistradas.entries.map((entry) {
                    final catNombre = entry.key;
                    final muestrasDeCat = entry.value;
                    final info = _obtenerInfoCategoria(catNombre);
                    return _construirCategoriaChip(
                      titulo: catNombre,
                      cantidad: muestrasDeCat.length,
                      icono: info.icono,
                      color: info.color,
                      onTap: () => _mostrarMuestrasDeCategoria(catNombre, muestrasDeCat),
                    );
                  }).toList(),
                ),
              ),
            ],
          ] else ...[
            // SI NO HAY MUESTRAS: estado vacío limpio sin muestras por defecto
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 60),
                child: Column(
                  children: [
                    Icon(Icons.biotech_rounded, size: 70, color: Colors.grey.shade400),
                    const SizedBox(height: 16),
                    Text(
                      'No hay muestras analizadas aún',
                      style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.grey.shade700),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Toca el botón inferior para abrir la cámara\ny analizar tu primera muestra con IA.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// Vista de la Colección completa
class _VistaColeccion extends StatelessWidget {
  final List<MuestraHistorial> muestras;
  final VoidCallback onActualizar;

  const _VistaColeccion({
    required this.muestras,
    required this.onActualizar,
  });

  @override
  Widget build(BuildContext context) {
    if (muestras.isEmpty) {
      return const Center(
        child: Text(
          'Aún no tienes muestras en tu colección.\n¡Ve a la cámara y analiza una!',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.grey, fontSize: 16),
        ),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: muestras.length,
      itemBuilder: (context, index) {
        final muestra = muestras[index];
        return Card(
          margin: const EdgeInsets.only(bottom: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (context) => PantallaHistorialChat(muestra: muestra),
                ),
              ).then((_) => onActualizar());
            },
            child: Row(
              children: [
                SizedBox(
                  width: 100,
                  height: 100,
                  child: muestra.esVideo
                      ? Container(
                          color: Colors.grey[800],
                          child: const Icon(Icons.videocam, color: Colors.white, size: 40),
                        )
                      : Image.file(
                          File(muestra.rutaArchivo),
                          fit: BoxFit.cover,
                          errorBuilder: (context, error, stackTrace) => Container(
                            color: Colors.grey[300],
                            child: const Icon(Icons.broken_image, color: Colors.grey),
                          ),
                        ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          muestra.titulo,
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          muestra.fecha,
                          style: TextStyle(color: Colors.grey[600], fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline, color: Colors.red),
                  onPressed: () async {
                    await HistorialService().eliminarMuestra(muestra.id);
                    onActualizar();
                  },
                )
              ],
            ),
          ),
        );
      },
    );
  }
}
