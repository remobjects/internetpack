namespace RemObjects.InternetPack.WebRTC;

uses RemObjects.Elements.RTL;

type
  // One host-candidate pair on an already source-filtered UDP flow.
  IceNomination = public class
  private
    fLocal,fRemote: IceDescription;
    fNominate,fControlling,fNominated,fChecked,fRequested: Boolean;
    fTransaction,fAddress: array of Byte;
    fTie: UInt64;
    fResponses: Int64;

    class method EqualBytes(a,b: array of Byte; start,count: Integer): Boolean;
    begin
      if (length(a) < start+count) or (length(b) <> count) then exit false;
      for i: Integer := 0 to count-1 do if a[start+i] <> b[i] then exit false;
      result := true;
    end;

  public
    constructor(aLocal,aRemote: IceDescription; aControlling: Boolean; aHost: String; aPort: UInt16);
    begin
      fLocal := aLocal;
      fRemote := aRemote;
      fControlling := aControlling;
      Host := aHost;
      Port := aPort;
      var parts := Host.Split('.',false);
      if parts.Count <> 4 then raise new Exception('Expected an IPv4 host candidate.');
      fAddress := new Byte[4];
      for i: Integer := 0 to 3 do begin
        var v := RemObjects.Elements.RTL.Convert.TryToInt32(parts[i]);
        if not assigned(v) or (v < 0) or (v > 255) then raise new Exception('Invalid IPv4 candidate.');
        fAddress[i] := Byte(v);
      end;
      var tie := IceDescription.RandomBytes(8);
      for i: Integer := 0 to 7 do fTie := (fTie shl 8) or tie[i];
    end;

    property Host: String; readonly;
    property Port: UInt16; readonly;
    property Checked: Boolean read fChecked;
    method Nominate;
    begin
      if not fNominate then begin
        fNominate := true;
        fRequested := false;
      end;
    end;
    property Responses: Int64 read fResponses;
    property Ready: Boolean read (fNominated and fChecked);
    method Check: array of Byte;
    begin
      if not fRequested then begin
        fTransaction := IceDescription.RandomBytes(12);
        fRequested := true;
      end;
      result := IceBinding.Request(fTransaction,fRemote.Username+':'+fLocal.Username,fRemote.Password,$6e0001ff,fTie,fControlling,fNominate);
    end;

    method Handle(a: array of Byte): nullable array of Byte;
    begin
      result := nil;
      if length(a) < 20 then exit;
      case SctpPacket.Read16(a,0) of
        $101: begin
          if fRequested and EqualBytes(a,fTransaction,8,12) and IceBinding.Verify(a,fRemote.Password) then begin
            fRequested := false;
            fChecked := true;
            inc(fResponses);
            if fNominate then fNominated := true;
          end;
        end;
        1: begin
          if not IceBinding.Verify(a,fLocal.Password) then exit;
          var want := RemObjects.Elements.RTL.Convert.ToUtf8Bytes(fLocal.Username+':'+fRemote.Username);
          var userOK,roleOK,priority,useCandidate: Boolean;
          var p := 20;
          while p+4 <= length(a) do begin
            var kind := SctpPacket.Read16(a,p);
            var size := Integer(SctpPacket.Read16(a,p+2));
            if kind = 8 then break;
            case kind of
              6: userOK := (size = length(want)) and EqualBytes(a,want,p+4,size);
              $24: priority := size = 4;
              $25: useCandidate := size = 0;
              $802a: roleOK := (size = 8) and not fControlling;
              $8029: roleOK := (size = 8) and fControlling;
            end;
            inc(p,4+((size+3) and not 3));
          end;
          if not userOK or not roleOK or not priority then exit;
          if useCandidate and not fControlling then fNominated := true;
          var transaction := new Byte[12];
          for i: Integer := 0 to 11 do transaction[i] := a[8+i];
          result := IceBinding.Success(transaction,fAddress,Port,fLocal.Password);
        end;
      end;
    end;
  end;
end.
