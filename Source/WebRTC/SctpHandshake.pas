namespace RemObjects.InternetPack.WebRTC;

type
  SctpHandshakeState = public enum (Closed, CookieWait, CookieEchoed, Established);

  // A single association on an authenticated DTLS connection. All calls are
  // serialized by that connection. The caller supplies fresh random values.
  SctpHandshake = public class
  private
    fLocalPort, fRemotePort: UInt16;
    fTag, fInitialTSN, fRemoteTag, fRemoteTSN: UInt32;
    fCookie: array of Byte;
    fState: SctpHandshakeState;

    method InitBody(aAck: Boolean): array of Byte;
    begin
      result := new Byte[if aAck then 20+length(fCookie) else 16];
      SctpPacket.Write32(result,0,fTag);
      SctpPacket.Write32(result,4,65536);
      SctpPacket.Write16(result,8,1);
      SctpPacket.Write16(result,10,1);
      SctpPacket.Write32(result,12,fInitialTSN);
      if aAck then begin
        SctpPacket.Write16(result,16,7);
        SctpPacket.Write16(result,18,UInt16(4+length(fCookie)));
        for i: Integer := 0 to length(fCookie)-1 do result[20+i] := fCookie[i];
      end;
    end;

    method Reply(kind: Byte; body: array of Byte): array of Byte;
    begin
      result := SctpPacket.Encode(fLocalPort,fRemotePort,fRemoteTag,kind,0,body);
    end;

  public
    constructor(aLocalPort, aRemotePort: UInt16; aVerificationTag, aInitialTSN: UInt32; aCookie: array of Byte);
    begin
      if (aVerificationTag = 0) or (length(aCookie) <> 32) or (aLocalPort = 0) or (aRemotePort = 0) then
        raise new Exception('Invalid SCTP association parameters.');
      fLocalPort := aLocalPort;
      fRemotePort := aRemotePort;
      fTag := aVerificationTag;
      fInitialTSN := aInitialTSN;
      fCookie := new Byte[32];
      for i: Integer := 0 to 31 do fCookie[i] := aCookie[i];
    end;

    property State: SctpHandshakeState read fState;
    property RemoteVerificationTag: UInt32 read fRemoteTag;
    property RemoteInitialTSN: UInt32 read fRemoteTSN;

    method Start: array of Byte;
    begin
      if not (fState in [SctpHandshakeState.Closed,SctpHandshakeState.CookieWait]) then
        raise new Exception('SCTP association has already started.');
      fState := SctpHandshakeState.CookieWait;
      result := SctpPacket.Encode(fLocalPort,fRemotePort,0,1,0,InitBody(false));
    end;

    method Handle(a: array of Byte): nullable array of Byte;
    begin
      result := nil;
      if not SctpPacket.Valid(a) or (SctpPacket.Read16(a,0) <> fRemotePort) or (SctpPacket.Read16(a,2) <> fLocalPort) then exit;
      var kind := a[12];
      var size := Integer(SctpPacket.Read16(a,14));
      var tag := SctpPacket.Read32(a,4);
      if ((kind = 1) and (tag <> 0)) or ((kind <> 1) and (tag <> fTag)) then exit;
      if kind in [1,2] then begin
        // INIT and INIT ACK must each be the only chunk in their packet.
        if (size < 20) or (12+((size+3) and not 3) <> length(a)) then exit;
        var remoteTag := SctpPacket.Read32(a,16);
        var remoteTSN := SctpPacket.Read32(a,28);
        if (remoteTag = 0) or (SctpPacket.Read16(a,24) = 0) or (SctpPacket.Read16(a,26) = 0) then exit;
        if kind = 1 then begin
          if fState <> SctpHandshakeState.Closed then exit;
          if (fRemoteTag <> 0) and ((remoteTag <> fRemoteTag) or (remoteTSN <> fRemoteTSN)) then exit;
          fRemoteTag := remoteTag;
          fRemoteTSN := remoteTSN;
          exit Reply(2,InitBody(true));
        end;
        if fState <> SctpHandshakeState.CookieWait then exit;
        var pos := 32;
        var cookie: array of Byte;
        while pos < 12+size do begin
          if pos+4 > 12+size then exit;
          var valueSize := Integer(SctpPacket.Read16(a,pos+2));
          if (valueSize < 4) or (pos+valueSize > 12+size) then exit;
          if SctpPacket.Read16(a,pos) = 7 then begin
            if (valueSize = 4) or assigned(cookie) then exit;
            cookie := new Byte[valueSize-4];
            for i: Integer := 0 to length(cookie)-1 do cookie[i] := a[pos+4+i];
          end;
          inc(pos,(valueSize+3) and not 3);
        end;
        if not assigned(cookie) then exit;
        fRemoteTag := remoteTag;
        fRemoteTSN := remoteTSN;
        fState := SctpHandshakeState.CookieEchoed;
        exit Reply(10,cookie);
      end;
      if (kind = 10) and (fRemoteTag <> 0) and
         (fState in [SctpHandshakeState.Closed,SctpHandshakeState.Established]) then begin
        if size <> 4+length(fCookie) then exit;
        var diff := 0;
        for i: Integer := 0 to length(fCookie)-1 do diff := diff or (a[16+i] xor fCookie[i]);
        if diff <> 0 then exit;
        fState := SctpHandshakeState.Established;
        exit Reply(11,nil);
      end;
      if (kind = 11) and (size = 4) and (fState = SctpHandshakeState.CookieEchoed) then
        fState := SctpHandshakeState.Established;
    end;
  end;
end.
