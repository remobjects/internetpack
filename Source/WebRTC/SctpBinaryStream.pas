namespace RemObjects.InternetPack.WebRTC;

type
  // Reliable ordered binary messages on pre-negotiated stream zero. Keep a
  // single MTU-sized DATA chunk in flight; retransmits retain their original TSN.
  SctpBinaryStream = public class
  private
    const PayloadPerChunk = 1024;
    const MaxMessage = 65536;
    var fLocalPort, fRemotePort, fOutboundSequence, fInboundSequence: UInt16;
    fLocalTag, fRemoteTag, fNextSend, fNextReceive: UInt32;
    fOutbound, fIncoming, fDelivered, fInFlight: array of Byte;
    fOffset, fUsed, fFlightSize, fRetries: Integer;
    fRetryAt: Int64;

    class method NextNumber(v: UInt32): UInt32;
    begin
      if v = UInt32($ffffffff) then exit 0;
      result := v+1;
    end;

    class method PreviousNumber(v: UInt32): UInt32;
    begin
      if v = 0 then exit UInt32($ffffffff);
      result := v-1;
    end;

    class method NextSequence(v: UInt16): UInt16;
    begin
      if v = UInt16($ffff) then exit 0;
      result := v+1;
    end;

    method Acknowledge: array of Byte;
    begin
      var body := new Byte[12];
      SctpPacket.Write32(body,0,PreviousNumber(fNextReceive));
      SctpPacket.Write32(body,4,if assigned(fDelivered) then 0 else UInt32(MaxMessage-fUsed));
      result := SctpPacket.Encode(fLocalPort,fRemotePort,fRemoteTag,3,0,body);
    end;

  public
    constructor(aLocalPort,aRemotePort: UInt16; aLocalTag,aRemoteTag,aFirstSend,aFirstReceive: UInt32);
    begin
      fLocalPort := aLocalPort;
      fRemotePort := aRemotePort;
      fLocalTag := aLocalTag;
      fRemoteTag := aRemoteTag;
      fNextSend := aFirstSend;
      fNextReceive := aFirstReceive;
    end;

    method TrySend(a: array of Byte): Boolean;
    begin
      if (length(a) = 0) or (length(a) > MaxMessage) then raise new Exception('Invalid WebRTC message size.');
      if assigned(fOutbound) then exit false;
      fOutbound := new Byte[length(a)];
      for i: Integer := 0 to length(a)-1 do fOutbound[i] := a[i];
      fOffset := 0;
      result := true;
    end;

    method Poll(aMonotonicMilliseconds: Int64): nullable array of Byte;
    begin
      if not assigned(fOutbound) then exit nil;
      if assigned(fInFlight) then begin
        if aMonotonicMilliseconds < fRetryAt then exit nil;
        if fRetries >= 8 then raise new Exception('SCTP data acknowledgment timed out.');
        inc(fRetries);
      end
      else begin
        fFlightSize := length(fOutbound)-fOffset;
        if fFlightSize > PayloadPerChunk then fFlightSize := PayloadPerChunk;
        var body := new Byte[12+fFlightSize];
        SctpPacket.Write32(body,0,fNextSend);
        SctpPacket.Write16(body,6,fOutboundSequence);
        SctpPacket.Write32(body,8,53); // WebRTC binary PPID
        for i: Integer := 0 to fFlightSize-1 do body[12+i] := fOutbound[fOffset+i];
        var flags: Byte := 0;
        if fOffset = 0 then flags := 2;
        if fOffset+fFlightSize = length(fOutbound) then flags := flags or 1;
        fInFlight := SctpPacket.Encode(fLocalPort,fRemotePort,fRemoteTag,0,flags,body);
        fRetries := 0;
      end;
      fRetryAt := aMonotonicMilliseconds + (1000 shl (if fRetries > 4 then 4 else fRetries));
      result := fInFlight;
    end;

    method Handle(a: array of Byte): nullable array of Byte;
    begin
      result := nil;
      if not SctpPacket.Valid(a) or (SctpPacket.Read16(a,0) <> fRemotePort) or
         (SctpPacket.Read16(a,2) <> fLocalPort) or (SctpPacket.Read32(a,4) <> fLocalTag) then exit;
      var offset := 12;
      var sendSack := false;
      while offset < length(a) do begin
        var size := Integer(SctpPacket.Read16(a,offset+2));
        case a[offset] of
          0: begin
            if size <= 16 then exit;
            sendSack := true;
            if (SctpPacket.Read32(a,offset+4) = fNextReceive) and not assigned(fDelivered) then begin
              var flags := a[offset+1];
              if ((flags and 4) <> 0) or (SctpPacket.Read16(a,offset+8) <> 0) or
                 (SctpPacket.Read16(a,offset+10) <> fInboundSequence) or (SctpPacket.Read32(a,offset+12) <> 53) then
                raise new Exception('Unsupported SCTP stream or payload.');
              if ((flags and 2) <> 0) <> (fUsed = 0) then raise new Exception('Invalid SCTP fragment sequence.');
              if size-16 > MaxMessage-fUsed then raise new Exception('WebRTC message exceeds receive limit.');
              if not assigned(fIncoming) then fIncoming := new Byte[MaxMessage];
              for i: Integer := 0 to size-17 do fIncoming[fUsed+i] := a[offset+16+i];
              inc(fUsed,size-16);
              fNextReceive := NextNumber(fNextReceive);
              if (flags and 1) <> 0 then begin
                fDelivered := new Byte[fUsed];
                for i: Integer := 0 to fUsed-1 do fDelivered[i] := fIncoming[i];
                fUsed := 0;
                fInboundSequence := NextSequence(fInboundSequence);
              end;
            end;
          end;
          3: begin
            if (size < 16) or (size <> 16+4*(Integer(SctpPacket.Read16(a,offset+12))+Integer(SctpPacket.Read16(a,offset+14)))) then exit;
            if assigned(fInFlight) and (SctpPacket.Read32(a,offset+4) = fNextSend) then begin
              fInFlight := nil;
              fNextSend := NextNumber(fNextSend);
              inc(fOffset,fFlightSize);
              if fOffset = length(fOutbound) then begin
                fOutbound := nil;
                fOutboundSequence := NextSequence(fOutboundSequence);
              end;
            end;
          end;
          6: raise new Exception('The remote SCTP peer aborted the association.');
        end;
        inc(offset,(size+3) and not 3);
      end;
      if sendSack then result := Acknowledge;
    end;

    method Receive: nullable array of Byte;
    begin
      result := fDelivered;
      fDelivered := nil;
    end;
  end;
end.
