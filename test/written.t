show prints declarations as they are written, with their documentation
comments, so a reader gets the comment and not an attribute with escaped
newlines. A line holding only ~ stands for a blank line.

  $ mkdir src
  $ sed 's/^~$//' > src/shop.mli <<'END'
  > (** Orders of a shop. *)
  > ~
  > (** {1 Types} *)
  > ~
  > type status =
  >   | Open  (** Still being filled. *)
  >   | Paid of int  (** The amount in cents. *)
  > (** Where an order stands. *)
  > ~
  > (** Read an order.
  > ~
  >     Returns [None] for an id that was never issued. *)
  > val find : int -> status option
  > ~
  > val pay : int -> int -> unit
  > (** [pay id cents] marks the order paid.
  >     Raises [Not_found] for an unknown id. *)
  > ~
  > (* An internal note, not documentation. *)
  > val count : unit -> int
  > END

A comment before a declaration comes with it.

  $ ../bin/ocai.exe show Shop.find src | sed 's/^$/~/'
  (** Read an order.
  ~
      Returns [None] for an id that was never issued. *)
  val find : int -> status option

So does one after it, and the comments inside a type.

  $ ../bin/ocai.exe show Shop.pay,Shop.status src
  (* Shop.pay: src/shop.mli *)
  val pay : int -> int -> unit
  (** [pay id cents] marks the order paid.
      Raises [Not_found] for an unknown id. *)
  (* Shop.status: src/shop.mli *)
  type status =
    | Open  (** Still being filled. *)
    | Paid of int  (** The amount in cents. *)
  (** Where an order stands. *)

An ordinary comment is not part of a declaration.

  $ ../bin/ocai.exe show Shop.count src
  val count : unit -> int

A whole interface keeps its section headings and drops the blank lines and
ordinary comments between declarations.

  $ ../bin/ocai.exe show Shop src | sed 's/^$/~/'
  (** Orders of a shop. *)
  (** {1 Types} *)
  type status =
    | Open  (** Still being filled. *)
    | Paid of int  (** The amount in cents. *)
  (** Where an order stands. *)
  (** Read an order.
  ~
      Returns [None] for an id that was never issued. *)
  val find : int -> status option
  val pay : int -> int -> unit
  (** [pay id cents] marks the order paid.
      Raises [Not_found] for an unknown id. *)
  val count : unit -> int

A comment that the parser gives to both of its neighbours is printed once.

  $ printf '%s\n' 'val a : int' '(** Between the two. *)' 'val b : int' > src/near.mli
  $ ../bin/ocai.exe show Near src
  val a : int
  (** Between the two. *)
  val b : int
