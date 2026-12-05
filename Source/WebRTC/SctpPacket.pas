namespace RemObjects.InternetPack.WebRTC;

type
  // RFC 9260 common header and chunks. Each packet passed here is one DTLS
  // application record, so its boundary must be preserved by the caller.
  SctpPacket = public static class
  public
    class method Read16(a: array of Byte; offset: Integer): UInt16;
    begin
      result := UInt16((UInt32(a[offset]) shl 8) or a[offset+1]);
    end;

    class method Read32(a: array of Byte; offset: Integer): UInt32;
    begin
      result := (UInt32(Read16(a,offset)) shl 16) or Read16(a,offset+2);
    end;

    class method Write16(a: array of Byte; offset: Integer; value: UInt16);
    begin
      a[offset] := Byte(value shr 8);
      a[offset+1] := Byte(value and $ff);
    end;

    class method Write32(a: array of Byte; offset: Integer; value: UInt32);
    begin
      Write16(a,offset,UInt16(value shr 16));
      Write16(a,offset+2,UInt16(value and $ffff));
    end;

    class method Checksum(a: array of Byte): UInt32;
    begin
      var crc := UInt32($ffffffff);
      for i: Integer := 0 to length(a)-1 do begin
        if (i < 8) or (i > 11) then crc := crc xor a[i];
        for j: Integer := 0 to 7 do
          if (crc and 1) = 1 then crc := (crc shr 1) xor UInt32($82f63b78)
          else crc := crc shr 1;
      end;
      result := not crc;
    end;

    class method Valid(a: array of Byte): Boolean;
    begin
      if (length(a) < 16) or (length(a) > 65535) or ((length(a) and 3) <> 0) then exit false;
      var crc := Checksum(a);
      for j: Integer := 0 to 3 do
        if a[8+j] <> Byte((crc shr (j*8)) and $ff) then exit false;
      var offset := 12;
      while offset < length(a) do begin
        var size := Integer(Read16(a,offset+2));
        if (size < 4) or (size > length(a)-offset) then exit false;
        inc(offset,(size+3) and not 3);
      end;
      result := offset = length(a);
    end;

    class method Encode(aSourcePort, aDestinationPort: UInt16; aTag: UInt32; aType, aFlags: Byte; aBody: array of Byte): array of Byte;
    begin
      if (length(aBody) > 65516) or (aSourcePort = 0) or (aDestinationPort = 0) then
        raise new Exception('Invalid SCTP packet size or port.');
      result := new Byte[16+((length(aBody)+3) and not 3)];
      Write16(result,0,aSourcePort);
      Write16(result,2,aDestinationPort);
      Write32(result,4,aTag);
      result[12] := aType;
      result[13] := aFlags;
      Write16(result,14,UInt16(4+length(aBody)));
      for i: Integer := 0 to length(aBody)-1 do result[16+i] := aBody[i];
      var crc := Checksum(result);
      for i: Integer := 0 to 3 do result[8+i] := Byte((crc shr (8*i)) and $ff);
    end;
  end;
end.
