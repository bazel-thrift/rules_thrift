package e2e;

import e2e.common.Color;
import e2e.common.Stroke;
import e2e.palette.Palette;
import e2e.shapes.Circle;
import e2e.shapes.Drawing;
import e2e.units.Length;
import e2e.units.Unit;
import java.util.List;
import java.util.Map;
import org.apache.thrift.TBase;
import org.apache.thrift.TDeserializer;
import org.apache.thrift.TSerializer;
import org.apache.thrift.protocol.TBinaryProtocol;
import org.apache.thrift.protocol.TCompactProtocol;
import org.apache.thrift.protocol.TProtocolFactory;

public final class ShapesTest {
  private static <T extends TBase<T, ?>> void roundTrip(TProtocolFactory protocol, T value, T decoded)
      throws Exception {
    byte[] bytes = new TSerializer(protocol).serialize(value);
    new TDeserializer(protocol).deserialize(decoded, bytes);
    if (!value.equals(decoded)) {
      throw new AssertionError(protocol.getClass().getSimpleName() + ": " + decoded + " != " + value);
    }
  }

  public static void main(String[] args) throws Exception {
    Color red = new Color().setRgb(0xff0000);
    Stroke stroke =
        new Stroke().setColor(red).setWidth(new Length().setValue(0.5).setUnit(Unit.IN)).setId(42L);
    Drawing drawing =
        new Drawing()
            .setCircles(
                List.of(new Circle().setRadius(new Length().setValue(2.5).setUnit(Unit.CM)).setStroke(stroke)));
    Palette palette = new Palette().setColors(Map.of("red", red));
    for (TProtocolFactory protocol : List.of(new TCompactProtocol.Factory(), new TBinaryProtocol.Factory())) {
      roundTrip(protocol, drawing, new Drawing());
      roundTrip(protocol, palette, new Palette());
    }
    System.out.println("ok");
  }
}
