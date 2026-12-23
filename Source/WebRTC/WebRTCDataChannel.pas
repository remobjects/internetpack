namespace RemObjects.InternetPack.WebRTC;

uses RemObjects.Elements.RTL;

type
  WebRTCDataChannel = public class
  private
    fSocket: IceDatagramSocket;
    fIdentity: DtlsIdentity;
    fTls: DtlsChannel;
    fLocal, fRemote: IceDescription;
    fIce,fChosen: IceNomination;
    fPairs := new List<IceNomination>;
    fStunHost: String;
    fStunPort: UInt16;
    fDiscovery: array of Byte;
    fGatherUntil,fNextDiscovery: Int64;

    fHandshake: SctpHandshake;
    fStream: SctpBinaryStream;
    fHost, fError: String;
    fOffer, fClosed: Boolean;
    fGuard := new Object;
    fExpiry, fNextCheck, fLastConsent, fNextInit: Int64;
    fPending: array of Byte;
    fTag, fTSN: UInt32;

    class method Millis: Int64;
    begin
      {$IF TOFFEE}
      result := Int64(Foundation.NSProcessInfo.processInfo.systemUptime*1000);
      {$ELSE}
      result := Int64(System.Diagnostics.Stopwatch.GetTimestamp / Double(System.Diagnostics.Stopwatch.Frequency)*1000);
      {$ENDIF}
    end;

    method RequireOpen;
    begin
      if assigned(fError) then raise new Exception(fError);
      if fClosed then raise new Exception('WebRTC connection is closed.');
      if (fExpiry <> 0) and (DateTime.UtcNow.ToUnixTimeSeconds >= fExpiry) then raise new Exception('Peer authorization expired.');
    end;

    method SendToPeer(a: array of Byte);
    begin
      fSocket.Send(a,fIce.Host,fIce.Port);
    end;

    method Gather(now: Int64);
    begin
      if now >= fGatherUntil then begin fDiscovery := nil; exit; end;
      if now >= fNextDiscovery then begin
        fSocket.Send(IceBinding.Discovery(fDiscovery),fStunHost,fStunPort);
        fNextDiscovery := now+500;
      end;
      for i: Integer := 0 to 31 do begin
        var host,mappedHost: String;
        var port,mappedPort: UInt16;
        var data := fSocket.Receive(out host,out port);
        if not assigned(data) then break;
        if (host = fStunHost) and (port = fStunPort) and IceBinding.MappedAddress(data,fDiscovery,out mappedHost,out mappedPort) then begin
          if (mappedHost <> fHost) or (mappedPort <> fSocket.Port) then begin
            fLocal.ReflexiveHost := mappedHost;
            fLocal.ReflexivePort := mappedPort;
          end;
          fDiscovery := nil;
          exit;
        end;
      end;
    end;

    method Pump;
    begin
      RequireOpen;
      if not assigned(fLocal) then exit;
      var now := Millis;
      if assigned(fDiscovery) then begin Gather(now); exit; end;
      if not assigned(fRemote) then exit;
      if fPairs.Count = 0 then begin
        fPairs.Add(new IceNomination(fLocal,fRemote,fOffer,fRemote.Host,fRemote.Port));
        if assigned(fRemote.ReflexiveHost) and ((fRemote.ReflexiveHost <> fRemote.Host) or (fRemote.ReflexivePort <> fRemote.Port)) then
          fPairs.Add(new IceNomination(fLocal,fRemote,fOffer,fRemote.ReflexiveHost,fRemote.ReflexivePort));
        fLastConsent := now;
      end;
      if now-fLastConsent >= 30000 then begin
        if not assigned(fLocal.ReflexiveHost) and not assigned(fRemote.ReflexiveHost) then
          raise new Exception('Direct connection timed out. Neither peer advertised a STUN candidate.');
        if not assigned(fLocal.ReflexiveHost) then raise new Exception('Direct connection timed out. Only the remote peer advertised a STUN candidate.');
        if not assigned(fRemote.ReflexiveHost) then raise new Exception('Direct connection timed out. Only this device advertised a STUN candidate.');
        raise new Exception('Both devices advertised STUN candidates, but no direct route answered.');
      end;
      if now >= fNextCheck then begin
        for each pair in fPairs do
          if not assigned(fChosen) or (pair = fChosen) then fSocket.Send(pair.Check,pair.Host,pair.Port);
        fNextCheck := now+(if assigned(fIce) then 5000 else 250);
      end;
      for i: Integer := 0 to 31 do begin
        var host: String;
        var port: UInt16;
        var data := fSocket.Receive(out host,out port);
        if not assigned(data) then break;
        if length(data) < 13 then continue;
        if data[0] < 4 then begin
          var pair: IceNomination := nil;
          for each candidate in fPairs do if (host = candidate.Host) and (port = candidate.Port) then begin pair := candidate; break; end;
          var learned := not assigned(pair);
          if learned then begin
            if assigned(fIce) or (fPairs.Count >= 8) or (SctpPacket.Read16(data,0) <> 1) or not IceBinding.Verify(data,fLocal.Password) then continue;
            pair := new IceNomination(fLocal,fRemote,fOffer,host,port);
          end;
          var count := pair.Responses;
          var response := pair.Handle(data);
          if assigned(response) then begin
            if learned then fPairs.Add(pair);
            fSocket.Send(response,host,port);
          end;
          if (count <> pair.Responses) and (not assigned(fChosen) or (pair = fChosen)) then fLastConsent := now;
          if fOffer and pair.Checked and not assigned(fChosen) then begin
            fChosen := pair;
            pair.Nominate;
            fNextCheck := now;
          end;
          if not assigned(fIce) and pair.Ready then begin fIce := pair; fChosen := pair; end;
        end
        else if assigned(fTls) and (host = fIce.Host) and (port = fIce.Port) and (data[0] in [20..63]) and (data[1] = $fe) then fTls.FeedRecord(data);
      end;
      if not assigned(fIce) then exit;
      if not assigned(fTls) then begin
        fTls := new DtlsChannel(fIdentity,fRemote.Fingerprint);
        fTls.StartRecords(not fOffer);
      end;
      if not fTls.RecordsReady then exit;
      for i: Integer := 0 to 31 do begin
        var recordBytes := fTls.TakeRecord;
        if not assigned(recordBytes) then break;
        SendToPeer(recordBytes);
      end;
      if not fTls.Established then exit;
      if not assigned(fHandshake) then begin
        var random := IceDescription.RandomBytes(8);
        fTag := SctpPacket.Read32(random,0);
        if fTag = 0 then fTag := 1;
        fTSN := SctpPacket.Read32(random,4);
        fHandshake := new SctpHandshake(fLocal.SctpPort,fRemote.SctpPort,fTag,fTSN,IceDescription.RandomBytes(32));
        if not fOffer then fPending := fHandshake.Start;
      end;
      for i: Integer := 0 to 31 do begin
        var data := fTls.Receive;
        if not assigned(data) then break;
        if length(data) < 16 then continue;
        if data[12] in [1,2,10,11] then begin
          var response := fHandshake.Handle(data);
          if assigned(response) then begin
            fTls.Send(response);
            if not fOffer then begin
              fPending := response;
              fNextInit := now+1000;
            end;
          end;
          if (fHandshake.State = SctpHandshakeState.Established) and not assigned(fStream) then begin
            fPending := nil;
            fStream := new SctpBinaryStream(fLocal.SctpPort,fRemote.SctpPort,fTag,fHandshake.RemoteVerificationTag,fTSN,fHandshake.RemoteInitialTSN);
          end;
        end
        else if assigned(fStream) then begin
          var response := fStream.Handle(data);
          if assigned(response) then fTls.Send(response);
        end;
      end;
      if assigned(fPending) and (now >= fNextInit) then begin
        fTls.Send(fPending);
        fNextInit := now+1000;
      end;
      if assigned(fStream) then for i: Integer := 0 to 15 do begin
        var outgoing := fStream.Poll(now);
        if not assigned(outgoing) then break;
        fTls.Send(outgoing);
      end;
    end;

    method Run;
    begin
      loop begin
        locking fGuard do begin
          if fClosed then exit;
          try
            Pump;
          except
            on e: Exception do begin
              fError := e.Message;
              ReleaseChannel;
              exit;
            end;
          end;
        end;
        RemObjects.Elements.RTL.Thread.Sleep(RemObjects.Elements.RTL.Units.Milliseconds(5));
      end;
    end;

    method ReleaseChannel;
    begin
      if fClosed then exit;
      fClosed := true;
      fTls:Close;
      fIdentity:Close;
      fSocket:Close;
    end;

  public
    constructor(aIceServers: String; aRelayOnly: Boolean := false; aBindAddress: String := '');
    begin
      if aRelayOnly then raise new Exception('TURN relay is unavailable.');
      var uri := aIceServers.Trim;
      if uri <> '' then begin
        if not uri.StartsWith('stun:') then raise new Exception('Expected a STUN UDP server URI.');
        var parts := uri.Substring(5).Split(':',false);
        if (parts.Count > 2) or (length(parts[0]) = 0) then raise new Exception('Invalid STUN server URI.');
        fStunPort := 3478;
        if parts.Count = 2 then begin
          var port := RemObjects.Elements.RTL.Convert.TryToInt32(parts[1]);
          if not assigned(port) or (port < 1) or (port > 65535) then raise new Exception('Invalid STUN server port.');
          fStunPort := UInt16(port);
        end;
        try
          for each addr in RemObjects.InternetPack.Dns.DnsLookup.ResolveAll(parts[0]) do begin
            var octets := addr.GetAddressBytes;
            if length(octets) <> 4 then continue;
            fStunHost := RemObjects.Elements.RTL.Convert.ToString(Int32(octets[0]));
            for i: Integer := 1 to 3 do fStunHost := fStunHost+'.'+RemObjects.Elements.RTL.Convert.ToString(Int32(octets[i]));
            break;
          end;
        except
          on e: Exception do fStunHost := nil; // Host candidates still work without DNS.
        end;
      end;
      fHost := if length(aBindAddress) > 0 then aBindAddress else IceDatagramSocket.LocalAddress;
      try
        // Advertise the LAN address, but let routing select the source for each destination.
        fSocket := new IceDatagramSocket(if length(aBindAddress) > 0 then aBindAddress else '0.0.0.0');
        fIdentity := new DtlsIdentity;
        var worker := new RemObjects.Elements.RTL.Thread(-> Run);
        worker.Start;
      except
        ReleaseChannel;
        raise;
      end;
    end;

    method Close;
    begin
      locking fGuard do ReleaseChannel;
    end;

    method LimitLifetime(aUnixExpiry: Int64);
    begin
      locking fGuard do begin
        RequireOpen;
        if aUnixExpiry <= DateTime.UtcNow.ToUnixTimeSeconds then raise new Exception('Invalid WebRTC connection deadline.');
        if (fExpiry = 0) or (aUnixExpiry < fExpiry) then fExpiry := aUnixExpiry;
      end;
    end;

    method StartDescription(aOffer: Boolean);
    begin
      locking fGuard do begin
        RequireOpen;
        if assigned(fLocal) or (assigned(fRemote) and aOffer) then raise new Exception('Unexpected local WebRTC description.');
        fOffer := aOffer;
        if assigned(fStunHost) then begin
          fDiscovery := IceDescription.RandomBytes(12);
          fGatherUntil := Millis+2200;
        end;
        fLocal := IceDescription.Local(fHost,fSocket.Port,fIdentity.Fingerprint,aOffer);
      end;
    end;

    method GatheredDescription: nullable String;
    begin
      locking fGuard do begin
        RequireOpen;
        if assigned(fDiscovery) then exit nil;
        result := fLocal:Encode;
      end;
    end;

    method SetRemoteDescription(aDescription: String; aOffer: Boolean);
    begin
      locking fGuard do begin
        RequireOpen;
        if assigned(fRemote) or (assigned(fLocal) and (fOffer = aOffer)) then raise new Exception('Unexpected remote WebRTC description.');
        fRemote := IceDescription.Decode(aDescription,aOffer);
      end;
    end;

    method IsConnected: Boolean;
    begin
      locking fGuard do begin
        RequireOpen;
        result := assigned(fStream);
      end;
    end;

    // SctpBinaryStream snapshots the payload before queueing it.
    method TrySend([Ownership(OwnershipKind.Shared)] aMessage: array of Byte): Boolean;
    begin
      locking fGuard do begin
        RequireOpen;
        result := assigned(fStream) and fStream.TrySend(aMessage);
      end;
    end;

    [ResultOwnership(OwnershipKind.Retained)]
    method Receive: nullable array of Byte;
    begin
      locking fGuard do begin
        RequireOpen;
        result := fStream:Receive;
      end;
    end;
  end;
end.
