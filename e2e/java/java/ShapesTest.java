package e2e;

import e2e.common.Color;
import e2e.common.Unit;
import e2e.shapes.Circle;
import e2e.shapes.Drawing;
import java.util.List;
import java.util.Map;
import org.apache.thrift.TDeserializer;
import org.apache.thrift.TSerializer;
import org.apache.thrift.protocol.TBinaryProtocol;
import org.apache.thrift.protocol.TCompactProtocol;
import org.apache.thrift.protocol.TProtocolFactory;

public final class ShapesTest {
  private static void roundTrip(TProtocolFactory protocol, Drawing drawing) throws Exception {
    byte[] bytes = new TSerializer(protocol).serialize(drawing);
    Drawing decoded = new Drawing();
    new TDeserializer(protocol).deserialize(decoded, bytes);
    if (!drawing.equals(decoded)) {
      throw new AssertionError(protocol.getClass().getSimpleName() + ": " + decoded + " != " + drawing);
    }
  }

  public static void main(String[] args) throws Exception {
    Color red = new Color().setRgb(0xff0000);
    Drawing drawing =
        new Drawing()
            .setCircles(List.of(new Circle().setRadius(2.5).setColor(red).setUnit(Unit.CM)))
            .setPalette(Map.of("red", red));
    roundTrip(new TCompactProtocol.Factory(), drawing);
    roundTrip(new TBinaryProtocol.Factory(), drawing);
    System.out.println("ok");
  }
}
