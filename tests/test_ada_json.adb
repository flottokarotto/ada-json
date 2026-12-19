--  SPDX-License-Identifier: 0BSD

with Ada.Directories;
with Ada.Streams.Stream_IO;
with Ada.Strings;
with Ada.Strings.Fixed;
with Ada.Strings.Unbounded;
with Ada.Text_IO;
with Ada.Unchecked_Conversion;
with Ada_JSON;
with Ada_JSON.Utility;
with Interfaces;

procedure Test_Ada_JSON is

   use Ada.Strings.Unbounded;
   use Ada_JSON;
   use type Int_64;

   Total_Tests : Natural := 0;
   Passed      : Natural := 0;

   procedure Assert (Cond : Boolean; Msg : String) is
   begin
      Total_Tests := Total_Tests + 1;
      if Cond then
         Passed := Passed + 1;
      else
         Ada.Text_IO.Put_Line ("FAIL: " & Msg);
         raise Program_Error with "Assertion failed: " & Msg;
      end if;
   end Assert;

   procedure Test_Primitives is
      V_Null : constant JSON_Value := Create;
      V_Bool : constant JSON_Value := Create (True);
      V_Int  : constant JSON_Value := Create (Integer'(42));
      V_LLI  : constant JSON_Value := Create (Long_Long_Integer'(-123456789));
      V_I64  : constant JSON_Value := Create (Int_64'(9_007_199_254_740_993));
      V_Flt  : constant JSON_Value := Create (Float'(1.5));
      V_LFlt : constant JSON_Value := Create (Long_Float'(3.14159));
      V_Str  : constant JSON_Value := Create (UTF8_String'("hello"));
      V_UStr : constant JSON_Value :=
        Create (To_Unbounded_String ("world"));
   begin
      Assert (V_Null.Kind = JSON_Null_Type, "Create null kind");
      Assert (V_Null = JSON_Null, "Create null equals JSON_Null");
      Assert (V_Null.Is_Empty, "Null Is_Empty");
      Assert (V_Null.Length = 0, "Null Length");

      Assert (V_Bool.Kind = JSON_Boolean_Type, "Bool kind");
      Assert (Boolean'(V_Bool.Get), "Bool Get");

      Assert (V_Int.Kind = JSON_Int_Type, "Integer kind");
      Assert (Integer'(V_Int.Get) = 42, "Integer Get");
      Assert (Long_Float'(V_Int.Get) = 42.0, "Integer as Long_Float");

      Assert (V_LLI.Kind = JSON_Int_Type, "LLI kind");
      Assert (Long_Long_Integer'(V_LLI.Get) = -123456789, "LLI Get");

      Assert (V_I64.Kind = JSON_Int_Type, "Int_64 kind");
      Assert (V_I64.Get_Int_64 = 9_007_199_254_740_993, "Int_64 Get_Int_64");
      Assert
        (Int_64'(V_I64.Get) = 9_007_199_254_740_993, "Int_64 overloaded Get");

      Assert (V_Flt.Kind = JSON_Float_Type, "Float kind");
      Assert (Float'(V_Flt.Get) = 1.5, "Float Get");

      Assert (V_LFlt.Kind = JSON_Float_Type, "Long_Float kind");
      Assert
        (abs (V_LFlt.Get_Long_Float - 3.14159) < 1.0E-12,
         "Long_Float Get_Long_Float");

      Assert (V_Str.Kind = JSON_String_Type, "String kind");
      Assert (UTF8_String'(V_Str.Get) = "hello", "String Get");

      Assert (V_UStr.Kind = JSON_String_Type, "Unbounded_String kind");
      Assert
        (UTF8_Unbounded_String'(V_UStr.Get) = To_Unbounded_String ("world"),
         "Unbounded_String Get");
   end Test_Primitives;

   procedure Test_Int_64_Edge_Cases is
      V_Min   : constant JSON_Value := Create (Int_64'First);
      V_Max   : constant JSON_Value := Create (Int_64'Last);
      V_Zero  : constant JSON_Value := Create (Int_64'(0));
      V_Neg1  : constant JSON_Value := Create (Int_64'(-1));
      V_P53   : constant JSON_Value := Create (Int_64'(2**53 + 1));
      V_N53   : constant JSON_Value := Create (Int_64'(-(2**53) - 1));
      Raised  : Boolean := False;
      Dummy   : Integer;
      pragma Unreferenced (Dummy);
      R_Min   : Read_Result;
      R_Max   : Read_Result;
      R_OverP : Read_Result;
      R_OverN : Read_Result;
   begin
      Assert (V_Min.Get_Int_64 = Int_64'First, "Int_64'First exact value");
      Assert (V_Max.Get_Int_64 = Int_64'Last, "Int_64'Last exact value");
      Assert (V_Zero.Get_Int_64 = 0, "Int_64 zero");
      Assert (V_Neg1.Get_Int_64 = -1, "Int_64 -1");
      Assert (V_P53.Get_Int_64 = 9_007_199_254_740_993, "2**53 + 1 exact");
      Assert (V_N53.Get_Int_64 = -9_007_199_254_740_993, "-2**53 - 1 exact");

      begin
         Dummy := V_Max.Get;
      exception
         when Constraint_Error =>
            Raised := True;
      end;
      Assert (Raised, "Int_64'Last Get as Integer raises Constraint_Error");

      Assert
        (UTF8_String'(Write (V_Min)) = "-9223372036854775808",
         "Serialize Int_64'First exact");
      Assert
        (UTF8_String'(Write (V_Max)) = "9223372036854775807",
         "Serialize Int_64'Last exact");

      R_Min := Read (UTF8_String'(Write (V_Min)));
      R_Max := Read (UTF8_String'(Write (V_Max)));
      Assert (R_Min.Success, "Parse Int_64'First succeeds");
      Assert (R_Max.Success, "Parse Int_64'Last succeeds");
      Assert
        (R_Min.Value.Kind = JSON_Int_Type
         and then R_Min.Value.Get_Int_64 = Int_64'First,
         "Round-trip Int_64'First");
      Assert
        (R_Max.Value.Kind = JSON_Int_Type
         and then R_Max.Value.Get_Int_64 = Int_64'Last,
         "Round-trip Int_64'Last");

      R_OverP := Read ("9223372036854775808");
      R_OverN := Read ("-9223372036854775809");
      Assert (R_OverP.Success, "Positive Int_64 overflow parses as float");
      Assert
        (R_OverP.Value.Kind = JSON_Float_Type,
         "Positive Int_64 overflow yields JSON_Float_Type");
      Assert (R_OverN.Success, "Negative Int_64 overflow parses as float");
      Assert
        (R_OverN.Value.Kind = JSON_Float_Type,
         "Negative Int_64 overflow yields JSON_Float_Type");
   end Test_Int_64_Edge_Cases;

   procedure Test_Objects is
      Obj       : constant JSON_Value := Create_Object;
      Arr       : JSON_Array := Empty_Array;
      Keys_Seen : Unbounded_String := Null_Unbounded_String;

      procedure Collect_Key (Name : UTF8_String; Value : JSON_Value) is
         pragma Unreferenced (Value);
      begin
         if Length (Keys_Seen) > 0 then
            Append (Keys_Seen, ",");
         end if;
         Append (Keys_Seen, Name);
      end Collect_Key;

      procedure Accum_Int
        (Sum   : in out Int_64;
         Name  : UTF8_String;
         Value : JSON_Value)
      is
         pragma Unreferenced (Name);
      begin
         if Value.Kind = JSON_Int_Type then
            Sum := Sum + Value.Get_Int_64;
         end if;
      end Accum_Int;

      procedure Sum_Ints is new Gen_Map_JSON_Object
        (Mapped => Int_64,
         CB     => Accum_Int);

      Total : Int_64 := 0;
   begin
      Assert (Obj.Kind = JSON_Object_Type, "Create_Object kind");
      Assert (Obj.Is_Empty, "New object is empty");
      Assert (Obj.Length = 0, "New object length 0");
      Assert (not Obj.Has_Field ("missing"), "Has_Field missing false");
      Assert (Obj.Get ("missing") = JSON_Null, "Get missing returns JSON_Null");
      Assert (not JSON_Null.Has_Field ("any"), "Has_Field on JSON_Null false");

      Obj.Set_Field ("flag", True);
      Obj.Set_Field ("small", Integer'(7));
      Obj.Set_Field ("lli", Long_Long_Integer'(99));
      Obj.Set_Field ("big", Int_64'(1_000_000_000_000));
      Obj.Set_Field ("flt", Float'(2.5));
      Obj.Set_Field_Long_Float ("lflt", 6.25);
      Obj.Set_Field ("name", UTF8_String'("Ada"));
      Obj.Set_Field ("uname", To_Unbounded_String ("2012"));
      Append (Arr, Create (Int_64'(10)));
      Obj.Set_Field ("arr", Arr);

      Obj.Set_Field_If_Not_Empty ("empty_s", UTF8_String'(""));
      Obj.Set_Field_If_Not_Empty ("empty_u", Null_Unbounded_String);
      Obj.Set_Field_If_Not_Empty ("empty_a", Empty_Array);
      Obj.Set_Field_If_Not_Empty ("nonempty_s", UTF8_String'("ok"));

      Assert (not Obj.Has_Field ("empty_s"), "Set_Field_If_Not_Empty str skip");
      Assert (not Obj.Has_Field ("empty_u"), "Set_Field_If_Not_Empty ustr skip");
      Assert (not Obj.Has_Field ("empty_a"), "Set_Field_If_Not_Empty arr skip");
      Assert (Obj.Has_Field ("nonempty_s"), "Set_Field_If_Not_Empty str set");

      Assert (Boolean'(Obj.Get ("flag")), "Obj Get bool");
      Assert (Integer'(Obj.Get ("small")) = 7, "Obj Get int");
      Assert (Long_Long_Integer'(Obj.Get ("lli")) = 99, "Obj Get lli");
      Assert (Int_64'(Obj.Get ("big")) = 1_000_000_000_000, "Obj Get Int_64");
      Assert (Float'(Obj.Get ("flt")) = 2.5, "Obj Get float");
      Assert (Long_Float'(Obj.Get ("lflt")) = 6.25, "Obj Get long_float");
      Assert (UTF8_String'(Obj.Get ("name")) = "Ada", "Obj Get string");
      Assert
        (UTF8_Unbounded_String'(Obj.Get ("uname")) =
         To_Unbounded_String ("2012"),
         "Obj Get unbounded");
      Assert (Length (JSON_Array'(Obj.Get ("arr"))) = 1, "Obj Get array");

      --  Overwrite existing field preserves insertion order
      Obj.Set_Field ("flag", False);
      Assert (not Boolean'(Obj.Get ("flag")), "Obj overwrite field");
      Obj.Map_JSON_Object (Collect_Key'Access);
      Assert
        (To_String (Keys_Seen) =
         "flag,small,lli,big,flt,lflt,name,uname,arr,nonempty_s",
         "Insertion order preserved on overwrite");

      Sum_Ints (Obj, Total);
      Assert
        (Total = Int_64'(7) + Int_64'(99) + Int_64'(1_000_000_000_000),
         "Gen_Map_JSON_Object sums Int_64 fields");

      Obj.Unset_Field ("nonempty_s");
      Assert (not Obj.Has_Field ("nonempty_s"), "Unset_Field removes key");

      Obj.Sort_Fields;
      Keys_Seen := Null_Unbounded_String;
      Obj.Map_JSON_Object (Collect_Key'Access);
      Assert
        (To_String (Keys_Seen) = "arr,big,flag,flt,lflt,lli,name,small,uname",
         "Sort_Fields sorts keys alphabetically");

      Obj.Clear;
      Assert (Obj.Is_Empty and then Obj.Length = 0, "Clear empties object");
   end Test_Objects;

   procedure Test_Arrays is
      Arr  : JSON_Array := Empty_Array;
      Arr2 : JSON_Array := Empty_Array;
      Arr3 : JSON_Array;
      Val  : JSON_Value;
      Idx  : Positive;
      Sum  : Int_64 := 0;

      function Less_Int (Left, Right : JSON_Value) return Boolean is
      begin
         return Left.Get_Int_64 < Right.Get_Int_64;
      end Less_Int;
   begin
      Assert (Is_Empty (Arr), "Empty_Array is empty");
      Assert (Length (Arr) = 0, "Empty_Array length 0");

      Append (Arr, Create (Int_64'(30)));
      Append (Arr, Create (Int_64'(10)));
      Prepend (Arr, Create (Int_64'(20)));
      Assert (Length (Arr) = 3, "Array length after append/prepend");
      Assert (Get (Arr, 1).Get_Int_64 = 20, "Prepend placed at index 1");
      Assert (Array_Element (Arr, 2).Get_Int_64 = 30, "Array_Element index 2");

      Set_Element (Arr, 2, Create (Int_64'(5)));
      Assert (Get (Arr, 2).Get_Int_64 = 5, "Set_Element updated index 2");

      Idx := Array_First (Arr);
      while Array_Has_Element (Arr, Idx) loop
         Sum := Sum + Array_Element (Arr, Idx).Get_Int_64;
         Idx := Array_Next (Arr, Idx);
      end loop;
      Assert (Sum = 35, "Array iteration helpers");

      Sort (Arr, Less_Int'Access);
      Assert (Get (Arr, 1).Get_Int_64 = 5, "Sorted element 1");
      Assert (Get (Arr, 2).Get_Int_64 = 10, "Sorted element 2");
      Assert (Get (Arr, 3).Get_Int_64 = 20, "Sorted element 3");

      Append (Arr2, Create (Int_64'(40)));
      Arr3 := Arr & Arr2;
      Assert (Length (Arr3) = 4, "Array & Array");
      Arr3 := Arr3 & Create (Int_64'(50));
      Assert (Length (Arr3) = 5 and then Get (Arr3, 5).Get_Int_64 = 50,
              "Array & JSON_Value");

      Val := Create (Arr);
      Assert (Val.Kind = JSON_Array_Type and then Val.Length = 3,
              "JSON_Value array wrapper");
      Val.Append (Create (Int_64'(99)));
      Assert (Val.Length = 4, "JSON_Value Append");
      Val.Sort (Less_Int'Access);
      Assert (Get (JSON_Array'(Val.Get), 4).Get_Int_64 = 99,
              "JSON_Value Sort");
      Val.Clear;
      Assert (Val.Is_Empty, "JSON_Value Clear array");

      Clear (Arr);
      Assert (Is_Empty (Arr), "Clear JSON_Array");
   end Test_Arrays;

   procedure Test_Clone_And_Equality is
      A      : constant JSON_Value := Create_Object;
      B      : JSON_Value;
      C      : JSON_Value;
      D      : constant JSON_Value := Create_Object;
      Inner  : constant JSON_Value := Create_Object;
   begin
      Inner.Set_Field ("x", Int_64'(1));
      A.Set_Field ("inner", Inner);
      A.Set_Field ("k", UTF8_String'("v"));

      --  Reference semantics on assignment
      B := A;
      B.Set_Field ("k", UTF8_String'("changed"));
      Assert (UTF8_String'(A.Get ("k")) = "changed",
              "Assignment shares underlying handle");

      --  Deep Clone isolates mutations
      C := A.Clone;
      C.Set_Field ("k", UTF8_String'("cloned"));
      C.Get ("inner").Set_Field ("x", Int_64'(999));
      Assert (UTF8_String'(A.Get ("k")) = "changed",
              "Clone isolates top-level mutation");
      Assert (Int_64'(A.Get ("inner").Get ("x")) = 1,
              "Clone isolates nested mutation");
      Assert (A /= C, "Mutated clone /= original");

      --  Order-independent object equality
      D.Set_Field ("k", UTF8_String'("changed"));
      D.Set_Field ("inner", Create_Object);
      D.Get ("inner").Set_Field ("x", Int_64'(1));
      Assert (A = D, "Object equality is order-independent");
   end Test_Clone_And_Equality;

   procedure Test_Parser_Valid is
      BOM    : constant String :=
        Character'Val (16#EF#) & Character'Val (16#BB#) & Character'Val (16#BF#);
      Sample : constant String :=
        BOM
        & " {" & ASCII.LF
        & "  ""null"": null," & ASCII.LF
        & "  ""bools"": [true, false]," & ASCII.LF
        & "  ""i64_max"": 9223372036854775807," & ASCII.LF
        & "  ""i64_min"": -9223372036854775808," & ASCII.LF
        & "  ""flt"": -12.5e+2," & ASCII.LF
        & "  ""esc"": ""\""\\\/\b\f\n\r\t""," & ASCII.LF
        & "  ""bmp"": ""\u00E4-\u20AC""," & ASCII.LF
        & "  ""emoji"": ""\uD83D\uDE00""" & ASCII.LF
        & "} ";
      Res    : constant Read_Result := Read (Sample);
      V      : JSON_Value;
      Tmp    : constant String := "/tmp/ada_json_test_file.json";
      F      : Ada.Streams.Stream_IO.File_Type;
      F_Res  : Read_Result;
      Miss   : Read_Result;
   begin
      Assert (Res.Success, "Valid complex JSON with BOM parses");
      V := Res.Value;
      Assert (V.Get ("null") = JSON_Null, "Parsed null");
      Assert
        (Boolean'(Get (JSON_Array'(V.Get ("bools")), 1).Get)
         and then not Boolean'(Get (JSON_Array'(V.Get ("bools")), 2).Get),
         "Parsed bool array");
      Assert (V.Get ("i64_max").Get_Int_64 = Int_64'Last, "Parsed Int_64'Last");
      Assert (V.Get ("i64_min").Get_Int_64 = Int_64'First, "Parsed Int_64'First");
      Assert
        (abs (V.Get ("flt").Get_Long_Float - (-1250.0)) < 1.0E-9,
         "Parsed exponent float");
      Assert
        (UTF8_String'(V.Get ("esc")) =
         """" & "\" & "/" & ASCII.BS & ASCII.FF & ASCII.LF & ASCII.CR
         & ASCII.HT,
         "Parsed standard escapes");
      Assert
        (UTF8_String'(V.Get ("bmp")) =
         Character'Val (16#C3#) & Character'Val (16#A4#) & "-"
         & Character'Val (16#E2#) & Character'Val (16#82#)
         & Character'Val (16#AC#),
         "Parsed \uXXXX BMP to UTF-8");
      Assert
        (UTF8_String'(V.Get ("emoji")) =
         Character'Val (16#F0#) & Character'Val (16#9F#)
         & Character'Val (16#98#) & Character'Val (16#80#),
         "Parsed UTF-16 surrogate pair to 4-byte UTF-8");

      --  Read_File test
      Ada.Streams.Stream_IO.Create
        (F, Ada.Streams.Stream_IO.Out_File, Tmp);
      String'Write (Ada.Streams.Stream_IO.Stream (F), Sample);
      Ada.Streams.Stream_IO.Close (F);

      F_Res := Read_File (Tmp);
      Ada.Directories.Delete_File (Tmp);
      Assert (F_Res.Success and then F_Res.Value = V,
              "Read_File matches Read");

      Miss := Read_File ("/tmp/ada_json_does_not_exist_12345.json");
      Assert (not Miss.Success, "Read_File on missing file fails cleanly");
   end Test_Parser_Valid;

   procedure Expect_Parse_Error (Input : String; Desc : String) is
      Res    : constant Read_Result := Read (Input);
      Raised : Boolean := False;
      Dummy  : JSON_Value;
   begin
      Assert (not Res.Success, "Expected error for: " & Desc);
      Assert (Res.Error.Line >= 1 and then Res.Error.Column >= 1,
              "Non-zero line/column for: " & Desc);
      Assert (Format_Parsing_Error (Res.Error)'Length > 0,
              "Format_Parsing_Error non-empty for: " & Desc);
      begin
         Dummy := Read (Input, "test.json");
      exception
         when Invalid_JSON_Stream =>
            Raised := True;
      end;
      Assert (Raised, "Read raises Invalid_JSON_Stream for: " & Desc);
   end Expect_Parse_Error;

   procedure Test_Parser_Errors is
      Deep : Unbounded_String;
   begin
      Expect_Parse_Error ("", "empty input");
      Expect_Parse_Error ("   " & ASCII.LF & "  ", "whitespace only");
      Expect_Parse_Error ("123 456", "trailing token");
      Expect_Parse_Error ("[1, 2,]", "trailing comma in array");
      Expect_Parse_Error ("{""a"": 1,}", "trailing comma in object");
      Expect_Parse_Error ("""unterminated", "unterminated string");
      Expect_Parse_Error ("""a" & ASCII.LF & "b""", "unescaped control char");
      Expect_Parse_Error ("""\x""", "invalid escape");
      Expect_Parse_Error ("""\uD83D""", "lone high surrogate");
      Expect_Parse_Error ("""\uD83Dabc""", "high surrogate not followed by \\u");
      Expect_Parse_Error ("""\uDE00""", "lone low surrogate");
      Expect_Parse_Error ("01", "leading zero");
      Expect_Parse_Error ("-01", "negative leading zero");
      Expect_Parse_Error (".5", "leading dot");
      Expect_Parse_Error ("1.", "trailing dot");
      Expect_Parse_Error ("+1", "leading plus");
      Expect_Parse_Error ("1e", "incomplete exponent");
      Expect_Parse_Error ("1e+", "incomplete exponent sign");
      Expect_Parse_Error ("[1, 2}", "mismatched bracket");
      Expect_Parse_Error ("{1: 2}", "non-string object key");

      for I in 1 .. 520 loop
         pragma Unreferenced (I);
         Append (Deep, "[");
      end loop;
      for I in 1 .. 520 loop
         pragma Unreferenced (I);
         Append (Deep, "]");
      end loop;
      Expect_Parse_Error (To_String (Deep), "nesting depth > 512");
   end Test_Parser_Errors;

   procedure Test_Serializer is
      Obj       : constant JSON_Value := Create_Object;
      Arr       : JSON_Array := Empty_Array;
      Expected_Compact : constant String :=
        "{""id"":9223372036854775807,""arr"":[1,true,null,""a\nb""],""empty"":{}}";
      Expected_Pretty : constant String :=
        "{" & ASCII.LF
        & "  ""id"": 9223372036854775807," & ASCII.LF
        & "  ""arr"": [" & ASCII.LF
        & "    1," & ASCII.LF
        & "    true," & ASCII.LF
        & "    null," & ASCII.LF
        & "    ""a\nb""" & ASCII.LF
        & "  ]," & ASCII.LF
        & "  ""empty"": {}" & ASCII.LF
        & "}";
      Ctrl : constant String := "" & Character'Val (1) & ASCII.CR & ASCII.HT;
      V_Ctrl : constant JSON_Value := Create (Ctrl);
      R1 : Read_Result;
      R2 : Read_Result;
   begin
      Append (Arr, Create (Int_64'(1)));
      Append (Arr, Create (True));
      Append (Arr, JSON_Null);
      Append (Arr, Create ("a" & ASCII.LF & "b"));

      Obj.Set_Field ("id", Int_64'Last);
      Obj.Set_Field ("arr", Arr);
      Obj.Set_Field ("empty", Create_Object);

      Assert
        (UTF8_String'(Write (Obj, Compact => True)) = Expected_Compact,
         "Compact serialization exact match");
      Assert
        (UTF8_String'(Write (Obj, Compact => False)) = Expected_Pretty,
         "Pretty serialization exact match");
      Assert
        (UTF8_String'(Write (V_Ctrl)) = """\u0001\r\t""",
         "Control character escaping");

      R1 := Read (UTF8_String'(Write (Obj, Compact => True)));
      R2 := Read (UTF8_String'(Write (Obj, Compact => False)));
      Assert (R1.Success and then R1.Value = Obj,
              "Compact round-trip equality");
      Assert (R2.Success and then R2.Value = Obj,
              "Pretty round-trip equality");
   end Test_Serializer;

   procedure Test_Float_Edge_Cases is
      function To_Long_Float is new Ada.Unchecked_Conversion
        (Interfaces.Unsigned_64, Long_Float);

      procedure Expect_Invalid_Float (Bits : Interfaces.Unsigned_64; Desc : String) is
         Raised : Boolean := False;
      begin
         begin
            declare
               F : constant Long_Float := To_Long_Float (Bits);
               V : constant JSON_Value := Create (F);
               S : constant String := Write (V);
               pragma Unreferenced (S);
            begin
               null;
            end;
         exception
            when Constraint_Error =>
               Raised := True;
         end;
         Assert (Raised, "Invalid Long_Float raises Constraint_Error: " & Desc);
      end Expect_Invalid_Float;

      Neg_Zero : constant Long_Float := -0.0;
      Tiny     : constant Long_Float := 1.0E-250;
      Huge     : constant Long_Float := 1.0E+250;
      R_NZ     : Read_Result;
      R_Tiny   : Read_Result;
      R_Huge   : Read_Result;
   begin
      Expect_Invalid_Float (16#7FF8_0000_0000_0000#, "NaN");
      Expect_Invalid_Float (16#7FF0_0000_0000_0000#, "+Inf");
      Expect_Invalid_Float (16#FFF0_0000_0000_0000#, "-Inf");

      R_NZ := Read (UTF8_String'(Write (Create (Neg_Zero))));
      Assert (R_NZ.Success and then R_NZ.Value.Kind = JSON_Float_Type
              and then R_NZ.Value.Get_Long_Float = 0.0,
              "Round-trip -0.0");

      R_Tiny := Read (UTF8_String'(Write (Create (Tiny))));
      Assert (R_Tiny.Success and then R_Tiny.Value.Kind = JSON_Float_Type
              and then abs (R_Tiny.Value.Get_Long_Float - Tiny) <= 1.0E-264,
              "Round-trip 1.0E-250");

      R_Huge := Read (UTF8_String'(Write (Create (Huge))));
      Assert (R_Huge.Success and then R_Huge.Value.Kind = JSON_Float_Type
              and then abs (R_Huge.Value.Get_Long_Float - Huge) <= 1.0E+236,
              "Round-trip 1.0E+250");
   end Test_Float_Edge_Cases;

   procedure Test_UTF8_Validation is
      Ae  : constant String := Character'Val (16#C3#) & Character'Val (16#A4#);
      Eur : constant String :=
        Character'Val (16#E2#) & Character'Val (16#82#) & Character'Val (16#AC#);
      Emo : constant String :=
        Character'Val (16#F0#) & Character'Val (16#9F#)
        & Character'Val (16#98#) & Character'Val (16#80#);
      Jp  : constant String :=
        Character'Val (16#E6#) & Character'Val (16#97#) & Character'Val (16#A5#)
        & Character'Val (16#E6#) & Character'Val (16#9C#) & Character'Val (16#AC#)
        & Character'Val (16#E8#) & Character'Val (16#AA#) & Character'Val (16#9E#);
      All_UTF8 : constant String := Ae & "-" & Eur & "-" & Emo & "-" & Jp;
      R        : constant Read_Result := Read ("""" & All_UTF8 & """");
   begin
      Assert (R.Success and then UTF8_String'(R.Value.Get) = All_UTF8,
              "Valid multi-byte UTF-8 round-trip");

      Expect_Parse_Error ("""" & Character'Val (16#80#) & """",
                          "UTF-8 lone continuation byte");
      Expect_Parse_Error
        ("""" & Character'Val (16#C0#) & Character'Val (16#AF#) & """",
         "UTF-8 overlong 2-byte");
      Expect_Parse_Error
        ("""" & Character'Val (16#E0#) & Character'Val (16#80#)
         & Character'Val (16#AF#) & """",
         "UTF-8 overlong 3-byte");
      Expect_Parse_Error
        ("""" & Character'Val (16#ED#) & Character'Val (16#A0#)
         & Character'Val (16#80#) & """",
         "UTF-8 raw surrogate U+D800");
      Expect_Parse_Error
        ("""" & Character'Val (16#F4#) & Character'Val (16#90#)
         & Character'Val (16#80#) & Character'Val (16#80#) & """",
         "UTF-8 code point > U+10FFFF");
      Expect_Parse_Error
        ("""" & Character'Val (16#C3#) & """",
         "UTF-8 truncated 2-byte");
      Expect_Parse_Error
        ("""" & Character'Val (16#E2#) & Character'Val (16#82#) & """",
         "UTF-8 truncated 3-byte");
      Expect_Parse_Error
        ("""" & Character'Val (16#F0#) & Character'Val (16#9F#)
         & Character'Val (16#98#) & """",
         "UTF-8 truncated 4-byte");
      Expect_Parse_Error
        ("""" & Character'Val (16#FF#) & """",
         "UTF-8 invalid byte 0xFF");
   end Test_UTF8_Validation;

   procedure Test_RFC8259_Suite is
      R_Nul   : constant Read_Result := Read ("""\u0000""");
      R_NegZ  : constant Read_Result := Read ("[-0]");
      R_ExpZ  : constant Read_Result := Read ("[0e0, 1e-00]");
      R_Empty : constant Read_Result := Read ("["""", {}, {"""":0}]");
      R_Dup   : constant Read_Result := Read ("{""a"":1,""a"":2}");
      R_WS    : constant Read_Result :=
        Read (ASCII.CR & ASCII.LF & ASCII.HT & " { ""x"" : 1 } " & ASCII.CR);
      Nul_Str : constant String := "" & Character'Val (0);
   begin
      Assert (R_Nul.Success and then UTF8_String'(R_Nul.Value.Get) = Nul_Str
              and then UTF8_String'(Write (R_Nul.Value)) = """\u0000""",
              "RFC 8259 embedded NUL round-trip");
      Assert (R_NegZ.Success
              and then Get (JSON_Array'(R_NegZ.Value.Get), 1).Kind = JSON_Int_Type
              and then Get (JSON_Array'(R_NegZ.Value.Get), 1).Get_Int_64 = 0,
              "RFC 8259 [-0]");
      Assert (R_ExpZ.Success
              and then Get (JSON_Array'(R_ExpZ.Value.Get), 1).Kind = JSON_Float_Type
              and then Get (JSON_Array'(R_ExpZ.Value.Get), 2).Get_Long_Float = 1.0,
              "RFC 8259 [0e0, 1e-00]");
      Assert (R_Empty.Success and then R_Empty.Value.Length = 3
              and then Get (JSON_Array'(R_Empty.Value.Get), 3).Get ("") = Create (Int_64'(0)),
              "RFC 8259 empty string/object/key");
      Assert (R_Dup.Success and then R_Dup.Value.Length = 1
              and then Int_64'(R_Dup.Value.Get ("a")) = 2,
              "RFC 8259 duplicate key keeps latest");
      Assert (R_WS.Success and then Int_64'(R_WS.Value.Get ("x")) = 1,
              "RFC 8259 CRLF and tab whitespace");

      Expect_Parse_Error ("NaN", "JSON5 NaN");
      Expect_Parse_Error ("Infinity", "JSON5 Infinity");
      Expect_Parse_Error ("-Infinity", "JSON5 -Infinity");
      Expect_Parse_Error ("'single'", "single-quoted string");
      Expect_Parse_Error ("/*comment*/1", "C comment");
      Expect_Parse_Error ("//comment" & ASCII.LF & "1", "line comment");
      Expect_Parse_Error ("{a:1}", "unquoted object key");
      Expect_Parse_Error ("0x1", "hex literal");
      Expect_Parse_Error ("-", "bare minus");
      Expect_Parse_Error ("-a", "minus before letter");
      Expect_Parse_Error ("1.e1", "missing fraction digit before exponent");
      Expect_Parse_Error ("0e", "incomplete exponent after 0");
      Expect_Parse_Error ("[1,,2]", "double comma in array");
      Expect_Parse_Error ("{""a""::1}", "double colon in object");
      Expect_Parse_Error ("""\u123""", "short \\uXXXX");
      Expect_Parse_Error ("""\u123G""", "non-hex \\uXXXX");
      Expect_Parse_Error ("""\uD800\uD800""", "two high surrogates");
   end Test_RFC8259_Suite;

   procedure Test_Large_Object is
      Obj : constant JSON_Value := Create_Object;
      R   : Read_Result;

      function Key_Name (I : Positive) return String is
      begin
         return "k_" & Ada.Strings.Fixed.Trim (Positive'Image (I), Ada.Strings.Left);
      end Key_Name;
   begin
      for I in 1 .. 2000 loop
         Obj.Set_Field (Key_Name (I), Int_64 (I));
      end loop;
      Assert (Obj.Length = 2000, "Large object length 2000");
      Assert (Int_64'(Obj.Get ("k_1")) = 1, "Large object lookup k_1");
      Assert (Int_64'(Obj.Get ("k_1000")) = 1000, "Large object lookup k_1000");
      Assert (Int_64'(Obj.Get ("k_2000")) = 2000, "Large object lookup k_2000");

      Obj.Set_Field ("k_1000", Int_64'(-42));
      Assert (Int_64'(Obj.Get ("k_1000")) = -42, "Large object overwrite k_1000");
      Assert (Obj.Length = 2000, "Large object length unchanged on overwrite");

      Obj.Unset_Field ("k_1");
      Obj.Unset_Field ("k_1000");
      Obj.Unset_Field ("k_2000");
      Assert (Obj.Length = 1997, "Large object length after 3 unsets");
      Assert (not Obj.Has_Field ("k_1")
              and then not Obj.Has_Field ("k_1000")
              and then not Obj.Has_Field ("k_2000"),
              "Unset keys absent in large object");
      Assert (Int_64'(Obj.Get ("k_2")) = 2
              and then Int_64'(Obj.Get ("k_1999")) = 1999,
              "Shifted keys intact after Unset_Field");

      Obj.Sort_Fields;
      Assert (Int_64'(Obj.Get ("k_2")) = 2
              and then Int_64'(Obj.Get ("k_1999")) = 1999,
              "Lookup works after Sort_Fields");

      R := Read (UTF8_String'(Write (Obj)));
      Assert (R.Success and then R.Value = Obj,
              "Large object serialize and round-trip equality");
   end Test_Large_Object;

   procedure Test_Lazy_Index_And_Escaped_Keys is
      Obj : constant JSON_Value := Create_Object;

      function Key_Name (I : Positive) return String is
      begin
         return "f_" & Ada.Strings.Fixed.Trim (Positive'Image (I), Ada.Strings.Left);
      end Key_Name;

      Ae  : constant String := Character'Val (16#C3#) & Character'Val (16#A4#);
      Raw : constant String :=
        "{""plain"":""hello" & Ae & """,""esc\nkey"":""a\tb\\c"",""" & Ae
        & "\u20AC"":123,""empty"":""""}";
      Eur : constant String :=
        Character'Val (16#E2#) & Character'Val (16#82#) & Character'Val (16#AC#);
      R   : constant Read_Result := Read (Raw);
      R2  : Read_Result;
   begin
      --  Below Index_Threshold (1..16)
      for I in 1 .. 16 loop
         Obj.Set_Field (Key_Name (I), Int_64 (I));
      end loop;
      Obj.Set_Field ("f_8", Int_64'(88));
      Obj.Sort_Fields;
      Assert (Int_64'(Obj.Get ("f_1")) = 1
              and then Int_64'(Obj.Get ("f_8")) = 88
              and then Int_64'(Obj.Get ("f_16")) = 16,
              "Lookups and Sort_Fields below lazy index threshold");

      --  Cross Index_Threshold (17..20)
      for I in 17 .. 20 loop
         Obj.Set_Field (Key_Name (I), Int_64 (I));
      end loop;
      Obj.Set_Field ("f_2", Int_64'(22));
      Assert (Int_64'(Obj.Get ("f_2")) = 22
              and then Int_64'(Obj.Get ("f_17")) = 17
              and then Int_64'(Obj.Get ("f_20")) = 20,
              "Lookups and overwrites after crossing lazy index threshold");

      Obj.Unset_Field ("f_10");
      Assert (not Obj.Has_Field ("f_10") and then Obj.Length = 19,
              "Unset_Field after crossing lazy index threshold");
      Obj.Sort_Fields;
      Assert (Int_64'(Obj.Get ("f_17")) = 17 and then Int_64'(Obj.Get ("f_20")) = 20,
              "Lookups after Sort_Fields with active hash index");

      --  Escaped & unescaped keys and UTF-8 fast-slice vs buffered paths
      Assert (R.Success, "Parse mixed escaped/unescaped/UTF-8 object");
      Assert (UTF8_String'(R.Value.Get ("plain")) = "hello" & Ae,
              "Fast-slice UTF-8 value");
      Assert (UTF8_String'(R.Value.Get ("esc" & ASCII.LF & "key")) =
              "a" & ASCII.HT & "b\c",
              "Buffered escaped key and value");
      Assert (Int_64'(R.Value.Get (Ae & Eur)) = 123,
              "Mixed raw UTF-8 + \\uXXXX escaped key");
      Assert (UTF8_String'(R.Value.Get ("empty")) = "",
              "Fast-slice empty string value");

      R2 := Read (UTF8_String'(Write (R.Value)));
      Assert (R2.Success and then R2.Value = R.Value,
              "Round-trip mixed escaped/UTF-8 object");
   end Test_Lazy_Index_And_Escaped_Keys;

   procedure Test_Utility is
      use Ada_JSON.Utility;

      procedure Expect_Utility_Error (Call_Kind : Positive; Input : String; Desc : String) is
         Raised : Boolean := False;
         Dummy  : Unbounded_String;
         pragma Unreferenced (Dummy);
      begin
         begin
            if Call_Kind = 1 then
               Dummy := Escape_Non_ASCII_String (Input);
            else
               Dummy := Un_Escape_String (Input);
            end if;
         exception
            when Invalid_JSON_Stream =>
               Raised := True;
         end;
         Assert (Raised, "Invalid_JSON_Stream raised for " & Desc);
      end Expect_Utility_Error;

      Ae       : constant String := Character'Val (16#C3#) & Character'Val (16#A4#);
      Eur      : constant String :=
        Character'Val (16#E2#) & Character'Val (16#82#) & Character'Val (16#AC#);
      Emo      : constant String :=
        Character'Val (16#F0#) & Character'Val (16#9F#)
        & Character'Val (16#98#) & Character'Val (16#80#);
      Ctrl_All : constant String :=
        "" & Character'Val (0) & ASCII.BS & ASCII.FF & ASCII.LF & ASCII.CR
        & ASCII.HT & Character'Val (16#1F#) & """\";
      U8_Mix   : constant String := "hi-" & Ae & "-" & Eur & "-" & Emo;
      Wrapped  : constant String := "prefix ""a\nb"" suffix";
      Slice_Raised : Boolean := False;
      Dummy_U  : Unbounded_String;
      pragma Unreferenced (Dummy_U);
   begin
      --  Escape_String
      Assert (UTF8_String'(Escape_String ("")) = """""",
              "Escape_String empty");
      Assert (UTF8_String'(Escape_String ("plain")) = """plain""",
              "Escape_String plain ASCII");
      Assert
        (UTF8_String'(Escape_String (Ctrl_All)) =
         """\u0000\b\f\n\r\t\u001F\""\\""",
         "Escape_String control chars, quotes, backslash");
      Assert (UTF8_String'(Escape_String (U8_Mix)) = """" & U8_Mix & """",
              "Escape_String preserves valid UTF-8");
      Assert
        (UTF8_Unbounded_String'(Escape_String ("ok")) =
         To_Unbounded_String ("""ok"""),
         "Escape_String Unbounded_String overload");

      --  Escape_Non_ASCII_String
      Assert (UTF8_String'(Escape_Non_ASCII_String ("abc")) = """abc""",
              "Escape_Non_ASCII_String plain ASCII");
      Assert
        (UTF8_String'(Escape_Non_ASCII_String (Ctrl_All)) =
         """\u0000\b\f\n\r\t\u001F\""\\""",
         "Escape_Non_ASCII_String control chars");
      Assert
        (UTF8_String'(Escape_Non_ASCII_String (U8_Mix)) =
         """hi-\u00E4-\u20AC-\uD83D\uDE00""",
         "Escape_Non_ASCII_String BMP and surrogate pair");
      Assert
        (UTF8_Unbounded_String'(Escape_Non_ASCII_String (Ae)) =
         To_Unbounded_String ("""\u00E4"""),
         "Escape_Non_ASCII_String Unbounded_String overload");

      Expect_Utility_Error
        (1, "bad" & Character'Val (16#80#),
         "Escape_Non_ASCII_String lone continuation");
      Expect_Utility_Error
        (1, "bad" & Character'Val (16#ED#) & Character'Val (16#A0#)
         & Character'Val (16#80#),
         "Escape_Non_ASCII_String raw surrogate");

      --  Un_Escape_String round-trips
      Assert
        (UTF8_String'(Un_Escape_String (UTF8_String'(Escape_String (Ctrl_All)))) =
         Ctrl_All,
         "Un_Escape_String round-trip Escape_String controls");
      Assert
        (UTF8_String'(Un_Escape_String (UTF8_String'(Escape_String (U8_Mix)))) =
         U8_Mix,
         "Un_Escape_String round-trip Escape_String UTF-8");
      Assert
        (UTF8_String'(Un_Escape_String
           (UTF8_String'(Escape_Non_ASCII_String (U8_Mix)))) = U8_Mix,
         "Un_Escape_String round-trip Escape_Non_ASCII_String");
      Assert
        (Un_Escape_String (Wrapped, 8, 13) =
         To_Unbounded_String ("a" & ASCII.LF & "b"),
         "Un_Escape_String slice overload");

      --  Un_Escape_String error cases
      Expect_Utility_Error (2, "unquoted", "Un_Escape_String unquoted");
      Expect_Utility_Error (2, "123", "Un_Escape_String non-string token");
      Expect_Utility_Error (2, """\q""", "Un_Escape_String invalid escape");
      Expect_Utility_Error (2, """\uD83D""", "Un_Escape_String lone surrogate");
      Expect_Utility_Error (2, """a""""b""", "Un_Escape_String trailing token");

      begin
         Dummy_U := Un_Escape_String (Wrapped, 10, 5);
      exception
         when Invalid_JSON_Stream =>
            Slice_Raised := True;
      end;
      Assert (Slice_Raised, "Un_Escape_String invalid slice bounds");
   end Test_Utility;

   procedure Test_Hardening_Fixes is
      use Ada_JSON.Utility;

      Del_Str  : constant String := "a" & Character'Val (16#7F#) & "b";
      Del_Esc  : constant String := "a" & Character'Val (16#7F#) & ASCII.LF & "b";
      Del_JSON : constant String :=
        "{""k" & Character'Val (16#7F#) & """:""" & Del_Str
        & """,""e"":""a" & Character'Val (16#7F#) & "\nb""}";
      R_Del    : constant Read_Result := Read (Del_JSON);
      R_Del_RT : Read_Result;

      Bad_UTF8 : constant String := "bad" & Character'Val (16#80#);
      Raised   : Boolean;
      Dummy_V  : JSON_Value;
      Dummy_U  : Unbounded_String;
      Obj_UTF8 : constant JSON_Value := Create_Object;

      A        : constant JSON_Value := Create_Object;
      B        : constant JSON_Value := Create_Object;
      Arr_Val  : constant JSON_Value := Create (Empty_Array);
      Raw_Arr  : JSON_Array := Empty_Array;
      Root     : constant JSON_Value := Create_Object;
      Shared   : constant JSON_Value := Create_Object;
      Mut_Obj  : constant JSON_Value := Create_Object;
      Visited_Count : Natural := 0;

      procedure Mutating_CB (Name : UTF8_String; Value : JSON_Value) is
         pragma Unreferenced (Value);
      begin
         Visited_Count := Visited_Count + 1;
         if Name = "a" then
            Mut_Obj.Unset_Field ("b");
         elsif Name = "c" then
            Mut_Obj.Clear;
         end if;
      end Mutating_CB;

      procedure Gen_Mutating_CB
        (Count : in out Natural;
         Name  : UTF8_String;
         Value : JSON_Value)
      is
         pragma Unreferenced (Value);
      begin
         Count := Count + 1;
         Mut_Obj.Unset_Field (Name);
         Mut_Obj.Set_Field ("added_" & Name, Int_64'(1));
      end Gen_Mutating_CB;

      procedure Gen_Mutate is new Gen_Map_JSON_Object
        (Mapped => Natural,
         CB     => Gen_Mutating_CB);

      Gen_Count : Natural := 0;
   begin
      --  1. ASCII DEL (0x7F) parsing and round-trip
      Assert (R_Del.Success, "Parse JSON with raw ASCII DEL (0x7F)");
      Assert
        (UTF8_String'(R_Del.Value.Get ("k" & Character'Val (16#7F#))) = Del_Str,
         "DEL in object key and fast-slice value");
      Assert (UTF8_String'(R_Del.Value.Get ("e")) = Del_Esc,
              "DEL in buffered escaped value");
      R_Del_RT := Read (UTF8_String'(Write (R_Del.Value)));
      Assert (R_Del_RT.Success and then R_Del_RT.Value = R_Del.Value,
              "DEL round-trip equality");

      --  2. UTF-8 validation on Create, Set_Field, and Utility.Escape_String
      Raised := False;
      begin
         Dummy_V := Create (UTF8_String'(Bad_UTF8));
      exception
         when Invalid_JSON_Stream =>
            Raised := True;
      end;
      Assert (Raised and then Dummy_V = JSON_Null,
              "Create (String) rejects invalid UTF-8");

      Raised := False;
      begin
         Dummy_V := Create (To_Unbounded_String (Bad_UTF8));
      exception
         when Invalid_JSON_Stream =>
            Raised := True;
      end;
      Assert (Raised, "Create (Unbounded_String) rejects invalid UTF-8");

      Raised := False;
      begin
         Obj_UTF8.Set_Field (Bad_UTF8, Int_64'(1));
      exception
         when Invalid_JSON_Stream =>
            Raised := True;
      end;
      Assert (Raised and then not Obj_UTF8.Has_Field (Bad_UTF8),
              "Set_Field rejects invalid UTF-8 key");

      Raised := False;
      begin
         Obj_UTF8.Set_Field ("k", UTF8_String'(Bad_UTF8));
      exception
         when Invalid_JSON_Stream =>
            Raised := True;
      end;
      Assert (Raised and then not Obj_UTF8.Has_Field ("k"),
              "Set_Field rejects invalid UTF-8 value");

      Raised := False;
      begin
         Dummy_U := Escape_String (Bad_UTF8);
      exception
         when Invalid_JSON_Stream =>
            Raised := True;
      end;
      Assert (Raised and then Length (Dummy_U) = 0,
              "Escape_String rejects invalid UTF-8");

      --  3. Cycle prevention
      Raised := False;
      begin
         A.Set_Field ("self", A);
      exception
         when Circular_Reference =>
            Raised := True;
      end;
      Assert (Raised and then A.Is_Empty,
              "Direct object self-cycle rejected cleanly");

      A.Set_Field ("b", B);
      Raised := False;
      begin
         B.Set_Field ("a", A);
      exception
         when Circular_Reference =>
            Raised := True;
      end;
      Assert (Raised and then B.Is_Empty,
              "Indirect object cycle rejected cleanly");

      Raised := False;
      begin
         Arr_Val.Append (Arr_Val);
      exception
         when Circular_Reference =>
            Raised := True;
      end;
      Assert (Raised and then Arr_Val.Is_Empty,
              "Direct array self-cycle rejected cleanly");

      Arr_Val.Append (A);
      Raised := False;
      begin
         A.Set_Field ("arr", Arr_Val);
      exception
         when Circular_Reference =>
            Raised := True;
      end;
      Assert (Raised and then not A.Has_Field ("arr"),
              "Mixed object/array cycle rejected cleanly");

      Append (Raw_Arr, B);
      Raised := False;
      begin
         B.Set_Field ("raw", Raw_Arr);
      exception
         when Circular_Reference =>
            Raised := True;
      end;
      Assert (Raised and then not B.Has_Field ("raw"),
              "JSON_Array containing target object rejected cleanly");

      --  Valid non-cyclic diamond DAG sharing
      Shared.Set_Field ("n", Int_64'(7));
      Root.Set_Field ("left", Shared);
      Root.Set_Field ("right", Shared);
      Assert (Int_64'(Root.Get ("left").Get ("n")) = 7
              and then Int_64'(Root.Get ("right").Get ("n")) = 7,
              "Non-cyclic shared DAG allowed");
      Assert (Root.Clone = Root, "Diamond DAG Clone equals original");

      --  4. Snapshot iteration during mutation
      Mut_Obj.Set_Field ("a", Int_64'(1));
      Mut_Obj.Set_Field ("b", Int_64'(2));
      Mut_Obj.Set_Field ("c", Int_64'(3));
      Mut_Obj.Map_JSON_Object (Mutating_CB'Access);
      Assert (Visited_Count = 3 and then Mut_Obj.Is_Empty,
              "Map_JSON_Object safely iterates snapshot across Unset/Clear");

      Mut_Obj.Set_Field ("x", Int_64'(10));
      Mut_Obj.Set_Field ("y", Int_64'(20));
      Gen_Mutate (Mut_Obj, Gen_Count);
      Assert (Gen_Count = 2
              and then not Mut_Obj.Has_Field ("x")
              and then not Mut_Obj.Has_Field ("y")
              and then Mut_Obj.Has_Field ("added_x")
              and then Mut_Obj.Has_Field ("added_y"),
              "Gen_Map_JSON_Object safely iterates snapshot across Unset/Set");
   end Test_Hardening_Fixes;

   procedure Test_SSO_Singletons_And_Fast_Paths is
      Obj    : constant JSON_Value := Create_Object;
      Cloned : JSON_Value;
      RT     : Read_Result;
      Keys   : constant array (1 .. 5) of Natural := (0, 23, 24, 25, 40);
      Vals   : constant array (1 .. 5) of Natural := (0, 31, 32, 33, 100);
      T1     : constant JSON_Value := Create (True);
      T2     : constant JSON_Value := Create (True);
      F1     : constant JSON_Value := Create (False);
      F2     : constant JSON_Value := Create (False);

      function Repeat (N : Natural; C : Character) return String is
         S : constant String (1 .. N) := (others => C);
      begin
         return S;
      end Repeat;

      procedure Check_Float (Src : String; Expected : Long_Float; Tol : Long_Float; Desc : String) is
         R : constant Read_Result := Read (Src);
      begin
         Assert (R.Success and then R.Value.Kind = JSON_Float_Type
                 and then abs (R.Value.Get_Long_Float - Expected) <= Tol,
                 Desc);
      end Check_Float;

      Big_Obj : constant JSON_Value := Create_Object;
      Big_Str : constant String := Repeat (5000, 'z');
      Big_RT  : Read_Result;
   begin
      --  SSO boundary lengths for keys (0, 23, 24, 25, 40) and values (0, 31, 32, 33, 100)
      for I in Keys'Range loop
         Obj.Set_Field
           (Repeat (Keys (I), 'k'),
            UTF8_String'(Repeat (Vals (I), 'v')));
      end loop;
      Assert (Obj.Length = 5, "SSO object holds all 5 boundary lengths");

      for I in Keys'Range loop
         Assert
           (UTF8_String'(Obj.Get (Repeat (Keys (I), 'k'))) =
            Repeat (Vals (I), 'v'),
            "SSO lookup and value match for key len" & Natural'Image (Keys (I)));
      end loop;

      Cloned := Obj.Clone;
      Assert (Cloned = Obj, "SSO Clone equals original");
      Obj.Sort_Fields;
      Assert (Cloned = Obj, "SSO Sort_Fields preserves equality");
      Obj.Unset_Field (Repeat (24, 'k'));
      Obj.Unset_Field (Repeat (25, 'k'));
      Assert (Obj.Length = 3 and then Cloned.Length = 5,
              "SSO Unset_Field isolates clone");

      RT := Read (UTF8_String'(Write (Cloned)));
      Assert (RT.Success and then RT.Value = Cloned,
              "SSO serialize and round-trip");

      --  Boolean singletons
      Assert (T1 = T2 and then F1 = F2 and then T1 /= F1,
              "Boolean singleton equality");
      Assert (T1.Clone = T2 and then F1.Clone = F2,
              "Boolean singleton Clone");
      Assert (Boolean'(T1.Get) and then not Boolean'(F1.Get),
              "Boolean singleton Get");

      --  Fast float parser boundaries and fallback paths
      Check_Float ("0.0", 0.0, 0.0, "Fast float 0.0");
      Check_Float ("-0.0", 0.0, 0.0, "Fast float -0.0");
      Check_Float ("123.456", 123.456, 1.0E-12, "Fast float 123.456");
      Check_Float ("-0.000125", -0.000125, 1.0E-18, "Fast float -0.000125");
      Check_Float ("1.23456789012345e+22", 1.23456789012345E+22, 1.0E+8,
                   "Fast float exp +22");
      Check_Float ("1.23456789012345e-22", 1.23456789012345E-22, 1.0E-36,
                   "Fast float exp -22");
      Check_Float ("1.234567890123456789", 1.234567890123456789, 1.0E-15,
                   "Fallback float > 15 digits");
      Check_Float ("1.0e+250", 1.0E+250, 1.0E+236,
                   "Fallback float large exponent");

      --  Out_Buffer heap spill (> 4096 bytes)
      Big_Obj.Set_Field ("payload", UTF8_String'(Big_Str));
      Big_Obj.Set_Field ("ok", True);
      Big_RT := Read (UTF8_String'(Write (Big_Obj)));
      Assert (Big_RT.Success and then Big_RT.Value = Big_Obj,
              "Out_Buffer heap spill round-trip");
   end Test_SSO_Singletons_And_Fast_Paths;

begin
   Test_Primitives;
   Test_Int_64_Edge_Cases;
   Test_Objects;
   Test_Arrays;
   Test_Clone_And_Equality;
   Test_Parser_Valid;
   Test_Parser_Errors;
   Test_Serializer;
   Test_Float_Edge_Cases;
   Test_UTF8_Validation;
   Test_RFC8259_Suite;
   Test_Large_Object;
   Test_Lazy_Index_And_Escaped_Keys;
   Test_Utility;
   Test_Hardening_Fixes;
   Test_SSO_Singletons_And_Fast_Paths;

   Ada.Text_IO.Put_Line
     ("All" & Natural'Image (Passed) & " /" & Natural'Image (Total_Tests)
      & " assertions passed.");
end Test_Ada_JSON;
