namespace RemObjects.InternetPack.WebRTC;

uses RemObjects.Elements.RTL;

type
  StunListener = public class
  private
    fSocket: IceDatagramSocket;

  public
    constructor(aAddress: String; aPort: UInt16);
    begin
      fSocket := new IceDatagramSocket(aAddress,aPort);
    end;

    property Port: UInt16 read fSocket.Port;

    // One bounded batch per tick keeps the public responder's output bounded.
    method ProcessPending;
    begin
      for i: Integer := 0 to 15 do begin
        var host: String;
        var sourcePort: UInt16;
        var packet := fSocket.Receive(out host,out sourcePort);
        if not assigned(packet) then exit;
        if (length(packet) < 20) or (length(packet) > 576) then continue;
        var parts := host.Split('.',false);
        if parts.Count <> 4 then continue;
        var address := new Byte[4];
        for j: Integer := 0 to 3 do address[j] := Byte(RemObjects.Elements.RTL.Convert.ToInt32(parts[j]));
        var response := IceBinding.DiscoveryReply(packet,address,sourcePort);
        if assigned(response) then fSocket.Send(response,host,sourcePort);
      end;
    end;

    method Close;
    begin
      fSocket.Close;
    end;
  end;
end.
