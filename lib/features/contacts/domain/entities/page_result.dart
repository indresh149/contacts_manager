import 'package:equatable/equatable.dart';

/// Outcome of pulling one remote page into the local cache.
class PageResult extends Equatable {
  const PageResult({required this.fetched, required this.total});

  final int fetched;
  final int total;

  @override
  List<Object?> get props => [fetched, total];
}
