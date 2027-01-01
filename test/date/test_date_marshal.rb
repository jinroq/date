# frozen_string_literal: true
require 'test/unit'
require 'date'

class TestDateMarshal < Test::Unit::TestCase

  # Named so Marshal can dump them (an anonymous class cannot be marshalled).
  class TagDate < Date
    attr_accessor :tag
  end

  class TagDateTime < DateTime
    attr_accessor :tag, :note
  end

  def test_marshal
    d = Date.new
    m = Marshal.dump(d)
    d2 = Marshal.load(m)
    assert_equal(d, d2)
    assert_equal(d.start, d2.start)
    assert_instance_of(String, d2.to_s)

    d = Date.today
    m = Marshal.dump(d)
    d2 = Marshal.load(m)
    assert_equal(d, d2)
    assert_equal(d.start, d2.start)
    assert_instance_of(String, d2.to_s)

    d = DateTime.now
    m = Marshal.dump(d)
    d2 = Marshal.load(m)
    assert_equal(d, d2)
    assert_equal(d.start, d2.start)
    assert_instance_of(String, d2.to_s)

    d = Date.today
    a = d.marshal_dump
    d.freeze
    assert(d.frozen?)
    expected_error = defined?(FrozenError) ? FrozenError : RuntimeError
    assert_raise(expected_error){d.marshal_load(a)}

    d = DateTime.now
    a = d.marshal_dump
    d.freeze
    assert(d.frozen?)
    expected_error = defined?(FrozenError) ? FrozenError : RuntimeError
    assert_raise(expected_error){d.marshal_load(a)}

    d = Date.new(2001, 2, 3)
    m = Marshal.dump(d)
    d2 = Marshal.load(m)
    assert_equal(d, d2)
    assert_equal(d.start, d2.start)
    assert_instance_of(String, d2.to_s)

    # Date no longer supports a fractional day.
    assert_raise(Date::Error) { Date.new + 1/2r }
  end

  def test_marshal_nth
    [Date.new(-123456,7,8), Date.new(2**40,3,31)].each do |d|
      assert_equal(d, Marshal.load(Marshal.dump(d)))
    end

    s = "\x04\bU:\tDate[\vi\xFAi\x04\xF4)#\ni\x00i\x00i\x00f\f2299161".b
    assert_equal(Date.new(-123456,7,8), Marshal.load(s))
  end

  def test_marshal_dump_matches_c_wire_format
    # The C extension stores jd split into (nth, jd-within-one-period) so the
    # stored jd stays in range; dumping the full jd with nth=0 (as we used to)
    # produces bytes the C extension refuses to load for a far date. Expected
    # values verified against the C extension 3.7.1.
    assert_equal([0, 2451944, 0, 0, 0, 2299161.0], Date.new(2001, 2, 3).marshal_dump)
    assert_equal([0, 2440588, 0, 0, 0, 2299161.0], Date.new(1970, 1, 1).marshal_dump)
    assert_equal([-1, 213342525, 0, 0, 0, 2299161.0], Date.new(-5000, 1, 1).marshal_dump)
    assert_equal([1, 7418843, 0, 0, 0, 2299161.0], Date.new(600000, 1, 1).marshal_dump)
    assert_equal([-1, 170076660, 0, 0, 0, 2299161.0], Date.new(-123456, 7, 8).marshal_dump)

    # DateTime dumps the UTC instant (local time minus the offset); the same
    # nth/jd split applies.
    assert_equal([0, 2451943, 68706, 0, 32400, 2299161.0],
                 DateTime.new(2001, 2, 3, 4, 5, 6, '+09:00').marshal_dump)
    assert_equal([-1, 170076659, 57723, 0, 32400, 2299161.0],
                 DateTime.new(-123456, 7, 8, 1, 2, 3, '+09:00').marshal_dump)

    # Byte-for-byte parity with the C extension's own dump (the very bytes the
    # load direction is tested against in test_marshal_nth), proving a Ruby
    # dump round-trips through the C extension.
    c_bytes = "\x04\bU:\tDate[\vi\xFAi\x04\xF4)#\ni\x00i\x00i\x00f\f2299161".b
    assert_equal(c_bytes, Marshal.dump(Date.new(-123456, 7, 8)))
  end

  def test_marshal_preserves_subclass_ivars
    # The C extension keeps a Date's state off-object, so a subclass's own
    # instance variables are generic ivars it copies through Marshal in both
    # directions. Match that: extra ivars must survive a dump/load round trip
    # (verified against the C extension 3.7.1, which returns "hello"/"x"/"y").
    d = TagDate.new(2001, 2, 3)
    d.tag = "hello"
    d2 = Marshal.load(Marshal.dump(d))
    assert_equal("hello", d2.tag)
    assert_equal(d, d2)
    assert_instance_of(TagDate, d2)

    t = TagDateTime.new(2001, 2, 3, 4, 5, 6, '+09:00')
    t.tag = "x"
    t.note = "y"
    t2 = Marshal.load(Marshal.dump(t))
    assert_equal("x", t2.tag)
    assert_equal("y", t2.note)
    assert_equal(t, t2)
    assert_equal(t.offset, t2.offset)

    # A subclass instance with no extra ivars still round-trips.
    e = TagDate.new(2001, 2, 3)
    e2 = Marshal.load(Marshal.dump(e))
    assert_nil(e2.tag)
    assert_equal(e, e2)
  end

  def test_marshal_load_old_format_offset
    d = DateTime.allocate
    d.marshal_load([Rational(0), Rational(1, 24), Date::ITALY])
    assert_equal(Rational(1, 24), d.offset)

    d = DateTime.allocate
    d.marshal_load([Rational(0), 1, Date::ITALY])
    assert_equal(1, d.offset)

    d = DateTime.allocate
    assert_warning(/invalid offset/) do
      d.marshal_load([Rational(0), 5, Date::ITALY])
    end
    assert_equal(0, d.offset)

    d = DateTime.allocate
    assert_warning(/invalid offset/) do
      d.marshal_load([Rational(0), -5, Date::ITALY])
    end
    assert_equal(0, d.offset)
  end

  def test_memsize
    require 'objspace'
    t = DateTime.new(2018, 11, 13)
    size = ObjectSpace.memsize_of(t)
    t2 = Marshal.load(Marshal.dump(t))
    assert_equal(t, t2)
    assert_equal(size, ObjectSpace.memsize_of(t2), "not reallocated but memsize changed")
  end
end
