import 'package:flutter/foundation.dart';
import '../data/catalog.dart';

/// One guest seat in a live/audio room.
class GuestSeat {
  final int index;

  /// The guest sitting here (null = empty seat).
  Host? guest;

  /// True when the guest's mic is live (drives the speaking ring).
  bool micLive;
  GuestSeat(this.index, {this.guest, this.micLive = false});
  bool get isEmpty => guest == null;
}

/// A seat request waiting for the host's decision.
class SeatRequest {
  final Host user;
  final int seatIndex;
  const SeatRequest({required this.user, required this.seatIndex});
}

/// Local room state for the multi-guest system (TT Live style):
/// seats, the viewer's own outgoing request, and the host's
/// incoming request queue.
///
/// Everything here is REAL local session state: the only person
/// who can request or occupy a seat from this device is the signed
/// -in user, and requests reach the host side through
/// ApiService.requestSeat / acceptSeat / declineSeat once the
/// streaming backend is connected. No viewers, guests or requests
/// are ever invented.
class RoomGuestController extends ChangeNotifier {
  final List<GuestSeat> seats;
  final List<SeatRequest> pendingRequests = [];

  /// The seat index this user has requested (viewer side), or null.
  int? myRequestedSeat;

  /// The seat this user currently occupies as a guest, or null.
  int? mySeat;

  RoomGuestController(int seatCount) : seats = List.generate(seatCount, (i) => GuestSeat(i));

  bool get iAmSeated => mySeat != null;
  bool get hasPendingMine => myRequestedSeat != null;

  GuestSeat seatAt(int i) => seats[i];

  /// Viewer side: ask the host for [seatIndex]. Returns false when
  /// the seat is taken or a request is already open.
  bool requestSeat(int seatIndex, Host me) {
    if (seatIndex < 0 || seatIndex >= seats.length) return false;
    if (!seats[seatIndex].isEmpty || myRequestedSeat != null || mySeat != null) return false;
    myRequestedSeat = seatIndex;
    notifyListeners();
    return true;
  }

  /// Viewer side: withdraw my open request.
  void cancelMyRequest() {
    myRequestedSeat = null;
    notifyListeners();
  }

  /// Registers an incoming request (host side). With the backend
  /// connected these arrive from real viewers via the API layer;
  /// locally this is also how the state is exercised in tests.
  void receiveRequest(SeatRequest request) {
    if (!seats[request.seatIndex].isEmpty) return;
    if (pendingRequests.any((r) => r.user.id == request.user.id)) return;
    pendingRequests.add(request);
    notifyListeners();
  }

  /// Host side: accept a request — the seat fills with the guest.
  bool accept(SeatRequest request) {
    final seat = seats[request.seatIndex];
    if (!seat.isEmpty) {
      pendingRequests.remove(request);
      notifyListeners();
      return false;
    }
    seat.guest = request.user;
    seat.micLive = true;
    pendingRequests.remove(request);
    if (request.user.id == 'me') {
      mySeat = request.seatIndex;
      myRequestedSeat = null;
    }
    notifyListeners();
    return true;
  }

  /// Host side: decline a request.
  void decline(SeatRequest request) {
    pendingRequests.remove(request);
    notifyListeners();
  }

  /// Removes a guest from a seat (host ends their turn, or the
  /// local user leaves their own seat).
  void clearSeat(int seatIndex) {
    final seat = seats[seatIndex];
    if (seat.guest?.id == 'me') mySeat = null;
    seat.guest = null;
    seat.micLive = false;
    notifyListeners();
  }

  /// Toggles the mic-live flag of an occupied seat (speaking ring).
  void setSeatMic(int seatIndex, bool live) {
    final seat = seats[seatIndex];
    if (seat.isEmpty) return;
    seat.micLive = live;
    notifyListeners();
  }
}
