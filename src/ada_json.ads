--  SPDX-License-Identifier: 0BSD

with Ada.Containers.Indefinite_Hashed_Maps;
with Ada.Containers.Vectors;
with Ada.Finalization;
with Ada.Strings.Hash;
with Ada.Strings.Unbounded;
with Interfaces;

package Ada_JSON is
--  GNATCOLL.JSON-compatible JSON DOM, parser, and serializer for Ada 2012
--  with first-class 64-bit signed integer (Int_64) support.
--
--  Semantics & Limitations:
--  * JSON_Value uses reference-counted handle semantics: assignment shares
--    the underlying node; use Clone for an independent deep copy.
--  * Shared JSON_Value handles are not thread-safe across concurrent Ada
--    tasks (reference counts are non-atomic).
--  * Circular references (e.g. inserting an object into itself) are
--    detected on container insertion and rejected with Circular_Reference.
--  * String constructors, encoders, and parsers validate UTF-8 per RFC 3629
--    and raise Invalid_JSON_Stream on invalid UTF-8 sequences.
--  * Integer literals outside Int_64'Range parsed from JSON fall back to
--    JSON_Float_Type (Long_Float).
--  * Because Create/Set_Field overload Integer, Long_Long_Integer, and
--    Int_64, bare integer literals must be qualified (e.g. Int_64'(42)).

   subtype Int_64 is Interfaces.Integer_64;
   --  Signed 64-bit integer type backed by Interfaces.Integer_64

   subtype UTF8_String is String;
   subtype UTF8_Unbounded_String is Ada.Strings.Unbounded.Unbounded_String;

   type JSON_Value_Type is
     (JSON_Null_Type,
      JSON_Boolean_Type,
      JSON_Int_Type,
      JSON_Float_Type,
      JSON_String_Type,
      JSON_Array_Type,
      JSON_Object_Type);
   --  Kind discriminant of a JSON_Value node

   subtype JSON_Elementary_Value_Type is
     JSON_Value_Type range JSON_Null_Type .. JSON_String_Type;

   subtype JSON_Container_Value_Type is
     JSON_Value_Type range JSON_Array_Type .. JSON_Object_Type;

   type JSON_Value is tagged private;
   --  Reference-counted handle representing any JSON value

   type JSON_Array is private;
   --  Value-semantic sequence of JSON_Value elements

   JSON_Null   : constant JSON_Value;
   Empty_Array : constant JSON_Array;

   Invalid_JSON_Stream : exception;
   --  Raised by exception-based Read overloads on malformed JSON input or on
   --  invalid UTF-8 sequences in string constructors/serializers.

   Circular_Reference : exception;
   --  Raised when inserting a JSON container would create a reference cycle.

   type Parsing_Error is record
      Line    : Natural := 0;
      Column  : Natural := 0;
      Message : Ada.Strings.Unbounded.Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
   end record;
   --  1-based location and message for a JSON parsing or file-reading error

   type Read_Result (Success : Boolean := True) is record
      case Success is
         when True =>
            Value : JSON_Value;
         when False =>
            Error : Parsing_Error;
      end case;
   end record;
   --  Result returned by non-throwing Read and Read_File functions

   function Format_Parsing_Error (Error : Parsing_Error) return String;
   --  Format a Parsing_Error as "<line>:<column>: <message>"

   --------------------------------------
   -- Equality, Inspection and Cloning --
   --------------------------------------

   function "=" (Left, Right : JSON_Value) return Boolean;
   function "=" (Left, Right : JSON_Array) return Boolean;

   function Kind (Val : JSON_Value) return JSON_Value_Type;
   function Is_Empty (Val : JSON_Value) return Boolean;
   function Length (Val : JSON_Value) return Natural;
   function Clone (Val : JSON_Value) return JSON_Value;

   ------------------
   -- Constructors --
   ------------------

   function Create return JSON_Value
     with Post => Create'Result.Kind = JSON_Null_Type;

   function Create (Val : Boolean) return JSON_Value
     with Post => Create'Result.Kind = JSON_Boolean_Type;

   function Create (Val : Integer) return JSON_Value
     with Post => Create'Result.Kind = JSON_Int_Type;

   function Create (Val : Long_Long_Integer) return JSON_Value
     with Post => Create'Result.Kind = JSON_Int_Type;

   function Create (Val : Int_64) return JSON_Value
     with Post => Create'Result.Kind = JSON_Int_Type;

   function Create (Val : Float) return JSON_Value
     with Post => Create'Result.Kind = JSON_Float_Type;

   function Create (Val : Long_Float) return JSON_Value
     with Post => Create'Result.Kind = JSON_Float_Type;

   function Create (Val : UTF8_String) return JSON_Value
     with Post => Create'Result.Kind = JSON_String_Type;

   function Create (Val : UTF8_Unbounded_String) return JSON_Value
     with Post => Create'Result.Kind = JSON_String_Type;

   function Create (Val : JSON_Array) return JSON_Value
     with Post => Create'Result.Kind = JSON_Array_Type;

   function Create_Object return JSON_Value
     with Post => Create_Object'Result.Kind = JSON_Object_Type;

   -------------------
   -- Value Getters --
   -------------------

   function Get (Val : JSON_Value) return Boolean
     with Pre => Val.Kind = JSON_Boolean_Type;

   function Get (Val : JSON_Value) return Integer
     with Pre => Val.Kind = JSON_Int_Type;

   function Get (Val : JSON_Value) return Long_Long_Integer
     with Pre => Val.Kind = JSON_Int_Type;

   function Get (Val : JSON_Value) return Int_64
     with Pre => Val.Kind = JSON_Int_Type;

   function Get_Int_64 (Val : JSON_Value) return Int_64
     with Pre => Val.Kind = JSON_Int_Type;

   function Get (Val : JSON_Value) return Float
     with Pre => Val.Kind in JSON_Float_Type | JSON_Int_Type;

   function Get (Val : JSON_Value) return Long_Float
     with Pre => Val.Kind in JSON_Float_Type | JSON_Int_Type;

   function Get_Long_Float (Val : JSON_Value) return Long_Float
     with Pre => Val.Kind in JSON_Float_Type | JSON_Int_Type;

   function Get (Val : JSON_Value) return UTF8_String
     with Pre => Val.Kind = JSON_String_Type;

   function Get (Val : JSON_Value) return UTF8_Unbounded_String
     with Pre => Val.Kind = JSON_String_Type;

   function Get (Val : JSON_Value) return JSON_Array
     with Pre => Val.Kind = JSON_Array_Type;

   -----------------------------
   -- Object Field Operations --
   -----------------------------

   function Has_Field
     (Val : JSON_Value; Field : UTF8_String) return Boolean;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return JSON_Value
     with Pre => Val.Kind = JSON_Object_Type;

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Boolean
     with Pre => Val.Kind = JSON_Object_Type and then Val.Has_Field (Field);

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Integer
     with Pre => Val.Kind = JSON_Object_Type and then Val.Has_Field (Field);

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Long_Long_Integer
     with Pre => Val.Kind = JSON_Object_Type and then Val.Has_Field (Field);

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Int_64
     with Pre => Val.Kind = JSON_Object_Type and then Val.Has_Field (Field);

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Float
     with Pre => Val.Kind = JSON_Object_Type and then Val.Has_Field (Field);

   function Get
     (Val : JSON_Value; Field : UTF8_String) return Long_Float
     with Pre => Val.Kind = JSON_Object_Type and then Val.Has_Field (Field);

   function Get
     (Val : JSON_Value; Field : UTF8_String) return UTF8_String
     with Pre => Val.Kind = JSON_Object_Type and then Val.Has_Field (Field);

   function Get
     (Val : JSON_Value; Field : UTF8_String) return UTF8_Unbounded_String
     with Pre => Val.Kind = JSON_Object_Type and then Val.Has_Field (Field);

   function Get
     (Val : JSON_Value; Field : UTF8_String) return JSON_Array
     with Pre => Val.Kind = JSON_Object_Type and then Val.Has_Field (Field);

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : JSON_Value)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Boolean)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Integer)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Long_Long_Integer)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Int_64)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Float)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Long_Float)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field_Long_Float
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : Long_Float)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : UTF8_String)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : UTF8_Unbounded_String)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : JSON_Array)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field_If_Not_Empty
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : UTF8_String)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field_If_Not_Empty
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : UTF8_Unbounded_String)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Set_Field_If_Not_Empty
     (Val        : JSON_Value;
      Field_Name : UTF8_String;
      Field      : JSON_Array)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Unset_Field
     (Val        : JSON_Value;
      Field_Name : UTF8_String)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Clear (Val : JSON_Value)
     with Pre => Val.Kind in JSON_Container_Value_Type;

   procedure Append (Val : JSON_Value; Item : JSON_Value)
     with Pre => Val.Kind = JSON_Array_Type;

   ---------------------------
   -- JSON_Array Operations --
   ---------------------------

   function Is_Empty (Arr : JSON_Array) return Boolean;
   function Length (Arr : JSON_Array) return Natural;

   function Get (Arr : JSON_Array; Index : Positive) return JSON_Value
     with Pre => Index <= Length (Arr);

   function Array_Element
     (Arr : JSON_Array; Index : Positive) return JSON_Value
     with Pre => Index <= Length (Arr);

   function Array_First (Arr : JSON_Array) return Positive;

   function Array_Has_Element
     (Arr : JSON_Array; Index : Positive) return Boolean;

   function Array_Next
     (Arr : JSON_Array; Index : Positive) return Positive;

   procedure Set_Element
     (Arr : in out JSON_Array; Index : Positive; Item : JSON_Value)
     with Pre => Index <= Length (Arr);

   procedure Append (Arr : in out JSON_Array; Val : JSON_Value);
   procedure Prepend (Arr : in out JSON_Array; Val : JSON_Value);
   procedure Clear (Arr : in out JSON_Array);

   procedure Sort
     (Arr  : in out JSON_Array;
      Less : access function (Left, Right : JSON_Value) return Boolean);

   function "&" (Left, Right : JSON_Array) return JSON_Array;
   function "&" (Left : JSON_Array; Right : JSON_Value) return JSON_Array;

   ---------------------------
   -- Iteration and Sorting --
   ---------------------------

   procedure Map_JSON_Object
     (Val : JSON_Value;
      CB  : access procedure (Name : UTF8_String; Value : JSON_Value))
     with Pre => Val.Kind = JSON_Object_Type;

   generic
      type Mapped is limited private;
      with procedure CB
        (User_Object : in out Mapped;
         Name        : UTF8_String;
         Value       : JSON_Value);
   procedure Gen_Map_JSON_Object
     (Val         : JSON_Value;
      User_Object : in out Mapped)
     with Pre => Val.Kind = JSON_Object_Type;

   procedure Sort
     (Val  : in out JSON_Value;
      Less : access function (Left, Right : JSON_Value) return Boolean)
     with Pre => Val.Kind = JSON_Array_Type;

   procedure Sort_Fields (Val : JSON_Value)
     with Pre => Val.Kind = JSON_Object_Type;

   -------------------------
   -- Reading and Writing --
   -------------------------

   function Read
     (Strm     : UTF8_String;
      Filename : String := "<data>") return JSON_Value;

   function Read
     (Strm     : UTF8_Unbounded_String;
      Filename : String := "<data>") return JSON_Value;

   function Read (Strm : UTF8_String) return Read_Result;
   function Read (Strm : UTF8_Unbounded_String) return Read_Result;
   function Read_File (Filename : String) return Read_Result;

   function Write
     (Item    : JSON_Value;
      Compact : Boolean := True) return UTF8_String;

   function Write
     (Item    : JSON_Value;
      Compact : Boolean := True) return UTF8_Unbounded_String;

private

   type JSON_Value_Record (Kind : JSON_Value_Type);
   type JSON_Value_Access is access all JSON_Value_Record;

   type JSON_Value is new Ada.Finalization.Controlled with record
      Data : JSON_Value_Access := null;
   end record;

   overriding procedure Adjust (Object : in out JSON_Value);
   overriding procedure Finalize (Object : in out JSON_Value);

   JSON_Null : constant JSON_Value :=
     (Ada.Finalization.Controlled with Data => null);

   package Val_Vectors is new Ada.Containers.Vectors
     (Index_Type   => Positive,
      Element_Type => JSON_Value);

   type JSON_Array is record
      Vals : Val_Vectors.Vector;
   end record;

   Empty_Array : constant JSON_Array :=
     (Vals => Val_Vectors.Empty_Vector);

   Key_Inline_Max : constant := 24;
   Str_Inline_Max : constant := 32;

   type Object_Field is record
      Key_Len    : Natural := 0;
      Key_Inline : String (1 .. Key_Inline_Max) := (others => ' ');
      Key_Long   : UTF8_Unbounded_String :=
        Ada.Strings.Unbounded.Null_Unbounded_String;
      Val        : JSON_Value;
   end record;

   package Field_Vectors is new Ada.Containers.Vectors
     (Index_Type   => Positive,
      Element_Type => Object_Field);

   package Field_Index_Maps is new Ada.Containers.Indefinite_Hashed_Maps
     (Key_Type        => UTF8_String,
      Element_Type    => Positive,
      Hash            => Ada.Strings.Hash,
      Equivalent_Keys => "=");

   type JSON_Value_Record (Kind : JSON_Value_Type) is record
      Ref_Count : Natural := 1;
      case Kind is
         when JSON_Null_Type =>
            null;
         when JSON_Boolean_Type =>
            Bool_Value : Boolean := False;
         when JSON_Int_Type =>
            Int_Value : Int_64 := 0;
         when JSON_Float_Type =>
            Flt_Value : Long_Float := 0.0;
         when JSON_String_Type =>
            Str_Len    : Natural := 0;
            Str_Inline : String (1 .. Str_Inline_Max) := (others => ' ');
            Str_Long   : UTF8_Unbounded_String :=
              Ada.Strings.Unbounded.Null_Unbounded_String;
         when JSON_Array_Type =>
            Arr_Value : JSON_Array := Empty_Array;
         when JSON_Object_Type =>
            Obj_Value : Field_Vectors.Vector := Field_Vectors.Empty_Vector;
            Obj_Index : Field_Index_Maps.Map := Field_Index_Maps.Empty_Map;
      end case;
   end record;

   function Is_Valid_UTF8 (Str : UTF8_String) return Boolean;
   procedure Validate_UTF8 (Str : UTF8_String);

end Ada_JSON;
