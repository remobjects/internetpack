namespace RemObjects.InternetPack.WebRTC;

type
  SctpOutboundMessage = assembly class
  public
    Payload: RemObjects.Elements.RTL.ImmutableBinary;
    Chunks: Integer;
    Sequence: UInt16;
    {$IF TOFFEE}
    FirstSend, FirstAck: Int64;
    Resends: Integer;
    {$ENDIF}
  end;

  // Reliable ordered binary messages on pre-negotiated stream zero.
  // Cumulative acknowledgments cover a bounded window of MTU-sized chunks.
  SctpBinaryStream = public class
  private
    const PayloadPerChunk = 1024;
    const MaxMessage = 65536;
    const MaxQueuedMessages = 4;
    var fLocalPort, fRemotePort, fOutboundSequence, fInboundSequence: UInt16;
    fLocalTag, fRemoteTag, fNextSend, fNextReceive: UInt32;
    fOutbound := new RemObjects.Elements.RTL.List<SctpOutboundMessage>;
    fIncoming: array of Byte;
    fDelivered := new RemObjects.Elements.RTL.List<RemObjects.Elements.RTL.ImmutableBinary>;
    fWindow: Integer := 4;
    fAcknowledged, fCursor, fSent, fChunks, fUsed, fRetries: Integer;
    fRetryAt: Int64;
    {$IF TOFFEE}
    fTraceAcks: Boolean := Foundation.NSUserDefaults.standardUserDefaults.boolForKey('PeerTraceAcks');
    {$ENDIF}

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
      SctpPacket.Write32(body,4,if fDelivered.Count >= 16 then 0 else UInt32(MaxMessage-fUsed));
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
      if fOutbound.Count >= MaxQueuedMessages then exit false;
      var message := new SctpOutboundMessage;
      message.Payload := new RemObjects.Elements.RTL.ImmutableBinary(a);
      message.Chunks := (length(a)+PayloadPerChunk-1) div PayloadPerChunk;
      message.Sequence := fOutboundSequence;
      fOutbound.Add(message);
      fOutboundSequence := NextSequence(fOutboundSequence);
      inc(fChunks,message.Chunks);
      result := true;
    end;

    method Poll(aMonotonicMilliseconds: Int64): nullable array of Byte;
    begin
      if fOutbound.Count = 0 then exit nil;
      if (fRetryAt <> 0) and (aMonotonicMilliseconds >= fRetryAt) then begin
        if fRetries >= 8 then raise new Exception('SCTP data acknowledgment timed out.');
        inc(fRetries);
        fCursor := fAcknowledged;
        fWindow := 1;
        fRetryAt := aMonotonicMilliseconds + (1000 shl (if fRetries > 4 then 4 else fRetries));
      end;
      if (fRetryAt = 0) and (fSent > fAcknowledged) then fRetryAt := aMonotonicMilliseconds+1000;
      if (fCursor >= fChunks) or (fCursor-fAcknowledged >= fWindow) then exit nil;

      // Cursor and ACK indexes are relative to the first queued message.
      var fragment := fCursor;
      var iMessage := 0;
      while fragment >= fOutbound[iMessage].Chunks do begin
        dec(fragment,fOutbound[iMessage].Chunks);
        inc(iMessage);
      end;
      var message := fOutbound[iMessage];
      var offset := fragment*PayloadPerChunk;
      var size := message.Payload.Length-offset;
      if size > PayloadPerChunk then size := PayloadPerChunk;
      var body := new Byte[12+size];
      SctpPacket.Write32(body,0,UInt32((UInt64(fNextSend)+UInt32(fCursor)) and $ffffffff));
      SctpPacket.Write16(body,6,message.Sequence);
      SctpPacket.Write32(body,8,53);
      var payload := message.Payload.Read(offset,size);
      for i: Integer := 0 to size-1 do body[12+i] := payload[i];
      var flags: Byte := 0;
      if fragment = 0 then flags := 2;
      {$IF TOFFEE}
      if fTraceAcks then begin
        if fCursor < fSent then inc(message.Resends)
        else if fragment = 0 then message.FirstSend := aMonotonicMilliseconds;
      end;
      {$ENDIF}
      inc(fCursor);
      if fCursor > fSent then fSent := fCursor;
      if fragment+1 = message.Chunks then flags := flags or 1;
      if fRetryAt = 0 then
        fRetryAt := aMonotonicMilliseconds + (1000 shl (if fRetries > 4 then 4 else fRetries));
      result := SctpPacket.Encode(fLocalPort,fRemotePort,fRemoteTag,0,flags,body);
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
            if (SctpPacket.Read32(a,offset+4) = fNextReceive) and (fDelivered.Count < 16) then begin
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
                fDelivered.Add(new RemObjects.Elements.RTL.ImmutableBinary(fIncoming, fUsed));
                fUsed := 0;
                fInboundSequence := NextSequence(fInboundSequence);
              end;
            end;
          end;
          3: begin
            if (size < 16) or (size <> 16+4*(Integer(SctpPacket.Read16(a,offset+12))+Integer(SctpPacket.Read16(a,offset+14)))) then exit;
            if fOutbound.Count > 0 then begin
              var ack := SctpPacket.Read32(a,offset+4);
              var index := (UInt64(ack)+UInt64($100000000)-UInt64(fNextSend)) and $ffffffff;
              if (index >= UInt64(fAcknowledged)) and (index < UInt64(fSent)) then begin
                fAcknowledged := Integer(index)+1;
                if fCursor < fAcknowledged then fCursor := fAcknowledged;
                if fWindow < 32 then inc(fWindow);
                fRetries := 0;
                fRetryAt := 0;
                // A cumulative ACK can cover several complete messages and part of the next.
                while (fOutbound.Count > 0) and (fAcknowledged > 0) do begin
                  var message := fOutbound[0];
                  {$IF TOFFEE}
                  if fTraceAcks and (message.Chunks > 1) then begin
                    var receivedAt := Int64(Foundation.NSProcessInfo.processInfo.systemUptime*1000);
                    if message.FirstAck = 0 then message.FirstAck := receivedAt-message.FirstSend;
                    if fAcknowledged >= message.Chunks then
                      Foundation.NSLog('%@', $'PeerAck complete bytes={message.Payload.Length} startMs={message.FirstSend} firstAckMs={message.FirstAck} elapsedMs={receivedAt-message.FirstSend} resent={message.Resends}');
                  end;
                  {$ENDIF}
                  if fAcknowledged < message.Chunks then break;
                  fNextSend := UInt32((UInt64(fNextSend)+UInt32(message.Chunks)) and $ffffffff);
                  dec(fAcknowledged,message.Chunks);
                  dec(fSent,message.Chunks);
                  dec(fCursor,message.Chunks);
                  dec(fChunks,message.Chunks);
                  fOutbound.RemoveAt(0);
                end;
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
      if fDelivered.Count = 0 then exit nil;
      result := fDelivered[0].ToArray;
      fDelivered.RemoveAt(0);
    end;
  end;
end.
