import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../app_bloc.dart';
import '../models/activity_rating.dart';
import '../models/marine_data.dart';
import '../models/sea_location.dart';
import '../models/swim_spot.dart';
import '../services/open_meteo.dart';
import '../services/overpass_service.dart';
import '../widgets/activity_card.dart';
import 'location_sheet.dart';

class SpotsScreen extends StatefulWidget {
  const SpotsScreen({super.key, this.overpass, this.api, this.onUseSpot});

  final OverpassService? overpass;
  final OpenMeteoApi? api;
  final VoidCallback? onUseSpot;

  @override
  State<SpotsScreen> createState() => _SpotsScreenState();
}

class _SpotsScreenState extends State<SpotsScreen> {
  late OverpassService _overpass;
  late OpenMeteoApi _api;
  bool _loading = true;
  String? _error;
  List<SwimSpot> _spots = const [];
  SeaLocation? _loadedFor;
  int _radiusKm = 25;
  int _loadSeq = 0;
  _SpotFilter _filter = _SpotFilter.all;
  bool _showMap = true;
  String? _selectedSpotId;
  final MapController _mapController = MapController();

  @override
  void initState() {
    super.initState();
    _overpass = widget.overpass ?? OverpassService();
    _api = widget.api ?? OpenMeteoApi();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadSpots());
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final location = context.read<AppBloc>().state.location;
    if (location != null && location != _loadedFor && !_loading) {
      _loadSpots();
    }
  }

  Future<void> _loadSpots() async {
    final location = context.read<AppBloc>().state.location;
    if (location == null) {
      setState(() {
        _loading = false;
        _spots = const [];
        _error = null;
      });
      return;
    }

    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
      _loadedFor = location;
    });

    try {
      final spots = await _overpass.fetchSpots(
        location.latitude,
        location.longitude,
        radiusKm: _radiusKm,
        limit: 20,
      );
      if (seq != _loadSeq || !mounted) return;

      // Render spots immediately; enrich conditions in the background.
      setState(() {
        _loading = false;
        _spots = spots;
      });

      await _enrichSpots(spots, seq);
    } on ApiException catch (e) {
      if (seq != _loadSeq || !mounted) return;
      setState(() {
        _loading = false;
        _error = e.message;
      });
    } catch (e) {
      if (seq != _loadSeq || !mounted) return;
      setState(() {
        _loading = false;
        _error = 'Could not load nearby spots: $e';
      });
    }
  }

  Future<void> _enrichSpots(List<SwimSpot> spots, int seq) async {
    // Limit concurrent requests to avoid hammering APIs.
    const batchSize = 4;
    final byId = <String, SwimSpot>{
      for (final spot in spots) spot.osmId: spot,
    };

    for (var i = 0; i < spots.length; i += batchSize) {
      if (seq != _loadSeq || !mounted) return;
      final batch = spots.skip(i).take(batchSize).toList();
      final results = await Future.wait(batch.map((spot) async {
        try {
          final weather = await _api.fetchWeather(spot.latitude, spot.longitude);
          MarineData? marine;
          var marineOk = false;
          try {
            marine = await _api.fetchMarine(spot.latitude, spot.longitude);
            marineOk = marine.hasData;
          } catch (_) {
            marine = null;
            marineOk = false;
          }
          final snapshot = ConditionsSnapshot.fromForecast(
            weather,
            marineOk ? marine : null,
          );
          return spot.copyWith(
            conditions: SpotConditions(
              snapshot: snapshot,
              rating: ActivityRater.rate(
                spot.isDive ? SeaActivity.freediving : SeaActivity.swimming,
                snapshot,
              ),
              seaSurfaceTemp: marine?.current.seaSurfaceTemperature,
            ),
          );
        } catch (_) {
          return spot;
        }
      }));

      if (seq != _loadSeq || !mounted) return;
      for (final enriched in results) {
        byId[enriched.osmId] = enriched;
      }
      setState(() {
        _spots = spots.map((s) => byId[s.osmId] ?? s).toList();
      });
    }
  }

  List<SwimSpot> get _visibleSpots {
    switch (_filter) {
      case _SpotFilter.all:
        return _spots;
      case _SpotFilter.swim:
        return _spots.where((s) => s.isSwim).toList();
      case _SpotFilter.dive:
        return _spots.where((s) => s.isDive).toList();
    }
  }

  void _selectSpot(SwimSpot spot) {
    setState(() => _selectedSpotId = spot.osmId);
    if (_showMap) {
      _mapController.move(ll.LatLng(spot.latitude, spot.longitude), 13);
    }
  }

  @override
  Widget build(BuildContext context) {
    final location = context.watch<AppBloc>().state.location;
    final scheme = Theme.of(context).colorScheme;

    if (location == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.explore, size: 64, color: scheme.primary),
              const SizedBox(height: 16),
              const Text('Choose a location to find swimming and diving spots.'),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => showLocationSheet(context),
                icon: const Icon(Icons.search),
                label: const Text('Choose location'),
              ),
            ],
          ),
        ),
      );
    }

    final visible = _visibleSpots;
    final selected = visible
        .where((s) => s.osmId == _selectedSpotId)
        .cast<SwimSpot?>()
        .firstWhere((s) => true, orElse: () => null);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Around ${location.name}',
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                tooltip: _showMap ? 'Show list' : 'Show map',
                onPressed: () => setState(() => _showMap = !_showMap),
                icon: Icon(_showMap ? Icons.list : Icons.map_outlined),
              ),
              IconButton(
                tooltip: 'Refresh spots',
                onPressed: _loading ? null : _loadSpots,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 10, label: Text('10 km')),
                  ButtonSegment(value: 25, label: Text('25 km')),
                  ButtonSegment(value: 50, label: Text('50 km')),
                ],
                selected: {_radiusKm},
                onSelectionChanged: (selection) {
                  setState(() => _radiusKm = selection.first);
                  _loadSpots();
                },
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: SegmentedButton<_SpotFilter>(
            segments: const [
              ButtonSegment(value: _SpotFilter.all, label: Text('All')),
              ButtonSegment(
                value: _SpotFilter.swim,
                label: Text('Swim'),
                icon: Icon(Icons.pool),
              ),
              ButtonSegment(
                value: _SpotFilter.dive,
                label: Text('Dive'),
                icon: Icon(Icons.scuba_diving),
              ),
            ],
            selected: {_filter},
            onSelectionChanged: (selection) {
              setState(() => _filter = selection.first);
            },
          ),
        ),
        const SizedBox(height: 8),
        Expanded(child: _buildBody(context, location, visible, selected)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: Text(
            'Spots from OpenStreetMap. Conditions are model forecasts for the area — '
            'always respect local signage and safety advice. Map © OpenStreetMap contributors.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 10.5, color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }

  Widget _buildBody(
    BuildContext context,
    SeaLocation location,
    List<SwimSpot> visible,
    SwimSpot? selected,
  ) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(strokeWidth: 2));
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.cloud_off, size: 48),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(_error!, textAlign: TextAlign.center),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _loadSpots,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    if (visible.isEmpty) {
      final label = switch (_filter) {
        _SpotFilter.all => 'swimming or diving spots',
        _SpotFilter.swim => 'swimming spots',
        _SpotFilter.dive => 'diving spots',
      };
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'No named $label within $_radiusKm km. '
            'Try a larger radius, another filter, or another location.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    if (_showMap) {
      return _MapAndList(
        location: location,
        spots: visible,
        selected: selected,
        mapController: _mapController,
        onSelect: _selectSpot,
        onUse: _useSpot,
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 6),
      itemCount: visible.length,
      itemBuilder: (context, index) => SpotTile(
        spot: visible[index],
        selected: visible[index].osmId == _selectedSpotId,
        onTap: () => _selectSpot(visible[index]),
        onUse: _useSpot,
      ),
    );
  }

  void _useSpot(SwimSpot spot) {
    final location = context.read<AppBloc>().state.location;
    context.read<AppBloc>().add(
      LocationSelected(
        SeaLocation(
          name: spot.name,
          latitude: spot.latitude,
          longitude: spot.longitude,
          admin: location?.admin,
          country: location?.country,
        ),
      ),
    );
    widget.onUseSpot?.call();
  }
}

enum _SpotFilter { all, swim, dive }

class _MapAndList extends StatefulWidget {
  const _MapAndList({
    required this.location,
    required this.spots,
    required this.selected,
    required this.mapController,
    required this.onSelect,
    required this.onUse,
  });

  final SeaLocation location;
  final List<SwimSpot> spots;
  final SwimSpot? selected;
  final MapController mapController;
  final ValueChanged<SwimSpot> onSelect;
  final ValueChanged<SwimSpot> onUse;

  @override
  State<_MapAndList> createState() => _MapAndListState();
}

class _MapAndListState extends State<_MapAndList> {
  bool _tileError = false;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final center = ll.LatLng(widget.location.latitude, widget.location.longitude);
    final markers = <Marker>[
      Marker(
        point: center,
        width: 44,
        height: 44,
        child: const _LocationMarker(),
      ),
      ...widget.spots.map((spot) {
        final isSelected = spot.osmId == widget.selected?.osmId;
        return Marker(
          point: ll.LatLng(spot.latitude, spot.longitude),
          width: isSelected ? 46 : 38,
          height: isSelected ? 46 : 38,
          child: GestureDetector(
            onTap: () => widget.onSelect(spot),
            child: _SpotMarker(spot: spot, selected: isSelected),
          ),
        );
      }),
    ];

    return Column(
      children: [
        Expanded(
          flex: 5,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Stack(
                children: [
                  FlutterMap(
                    mapController: widget.mapController,
                    options: MapOptions(
                      initialCenter: center,
                      initialZoom: 11,
                      minZoom: 3,
                      maxZoom: 18,
                      backgroundColor: const Color(0xFFEAF2F8),
                    ),
                    children: [
                      TileLayer(
                        urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                        userAgentPackageName: 'io.github.gichuregaston.capitan',
                        errorTileCallback: (tile, error, stackTrace) {
                          debugPrint('Tile load error: $error');
                          if (!_tileError && mounted) {
                            setState(() => _tileError = true);
                          }
                        },
                      ),
                      MarkerLayer(markers: markers),
                      SimpleAttributionLayer.singleLink(
                        text: 'OpenStreetMap contributors',
                        onTap: () {},
                        alignment: Alignment.bottomLeft,
                      ),
                    ],
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Card(
                      elevation: 0,
                      color: scheme.surface.withValues(alpha: 0.92),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _LegendRow(
                              color: scheme.primary,
                              icon: Icons.pool,
                              label: 'Swim',
                            ),
                            const SizedBox(height: 6),
                            _LegendRow(
                              color: scheme.tertiary,
                              icon: Icons.scuba_diving,
                              label: 'Dive',
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_tileError)
                    Positioned(
                      left: 10,
                      bottom: 10,
                      child: Card(
                        color: scheme.errorContainer.withValues(alpha: 0.95),
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            'Map tiles failed to load. Check internet access.',
                            style: TextStyle(
                              fontSize: 11,
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        if (widget.selected case final spot?)
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: SpotTile(
              spot: spot,
              selected: true,
              onTap: () => widget.onSelect(spot),
              onUse: widget.onUse,
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Text(
              'Tap a marker to see spot details.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

class _LocationMarker extends StatelessWidget {
  const _LocationMarker();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: scheme.error,
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: const [
          BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: const Icon(Icons.my_location, color: Colors.white, size: 20),
    );
  }
}

class _SpotMarker extends StatelessWidget {
  const _SpotMarker({required this.spot, required this.selected});

  final SwimSpot spot;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = spot.isDive ? scheme.tertiary : scheme.primary;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      decoration: BoxDecoration(
        color: selected ? color : color.withValues(alpha: 0.92),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: selected ? 2.5 : 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.22),
            blurRadius: selected ? 8 : 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Icon(
        spot.isDive ? Icons.scuba_diving : Icons.pool,
        color: Colors.white,
        size: selected ? 22 : 18,
      ),
    );
  }
}

class _LegendRow extends StatelessWidget {
  const _LegendRow({required this.color, required this.icon, required this.label});
  final Color color;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        Text(label, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}

class SpotTile extends StatelessWidget {
  const SpotTile({
    super.key,
    required this.spot,
    required this.onUse,
    this.onTap,
    this.selected = false,
  });

  final SwimSpot spot;
  final ValueChanged<SwimSpot> onUse;
  final VoidCallback? onTap;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final rating = spot.swimmingRating;
    final isDive = spot.isDive;

    return Card(
      elevation: 0,
      color: selected ? scheme.primaryContainer.withValues(alpha: 0.22) : null,
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _SpotAvatar(spot: spot),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Text(
                            spot.name,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        _TypeBadge(isDive: isDive),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        spot.surfaceLabel,
                        '${spot.distanceKm.toStringAsFixed(1)} km away',
                        if (spot.supervised == true) 'Lifeguarded',
                      ].join(' · '),
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (rating != null)
                      ActivityCard(rating: rating, compact: true)
                    else
                      Text(
                        isDive
                            ? 'Tap “Use location” to load marine conditions for this dive spot.'
                            : 'Tap “Use location” to load swimming conditions for this spot.',
                        style: TextStyle(
                          fontSize: 12,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: TextButton.icon(
                        onPressed: () => onUse(spot),
                        icon: const Icon(Icons.my_location, size: 16),
                        label: const Text('Use location'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SpotAvatar extends StatelessWidget {
  const _SpotAvatar({required this.spot});
  final SwimSpot spot;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = spot.isDive ? scheme.tertiary : scheme.primary;
    return CircleAvatar(
      radius: 18,
      backgroundColor: color.withValues(alpha: 0.14),
      child: Icon(
        spot.isDive ? Icons.scuba_diving : Icons.pool,
        color: color,
        size: 20,
      ),
    );
  }
}

class _TypeBadge extends StatelessWidget {
  const _TypeBadge({required this.isDive});
  final bool isDive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = isDive ? scheme.tertiary : scheme.primary;
    final label = isDive ? 'Dive' : 'Swim';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}
