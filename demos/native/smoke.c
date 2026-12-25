/* Exercise the actual FFI boundary without a device or window system. */
#include <caml/callback.h>
#include <caml/memory.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

enum { FRAME_BYTES = 360 * 600 * 4 };

// Match the widget tags and screen fields consumed by the Apple adapter.
static int check_window(void) {
    CAMLparam0();
    CAMLlocal3(mac, phone, model);
    const value *start = caml_named_value("switchyard_window");
    if (!start) CAMLreturn(1);
    mac = caml_callback(*start, Val_false);
    phone = caml_callback(*start, Val_true);
    model = caml_callback2(mac, Val_int(-1), Val_int(0));
    if (Wosize_val(model) != 9 || Wosize_val(Field(model, 1)) != 8 ||
        strcmp(String_val(Field(model, 6)), "12 min")) CAMLreturn(1);
    model = caml_callback2(mac, Val_int(3), Val_int(1));
    if (strcmp(String_val(Field(model, 6)), "14 min") ||
        Wosize_val(Field(model, 8)) != 4) CAMLreturn(1);
    model = caml_callback2(phone, Val_int(1), Val_int(0));
    if (strcmp(String_val(Field(model, 6)), "12 min") ||
        Int_val(Field(Field(Field(Field(model, 2), 0), 0), 2)) != 7) CAMLreturn(1);
    CAMLreturn(0);
}

static int check(void) {
    CAMLparam0();
    CAMLlocal3(first, second, restored);
    const value *render = caml_named_value("switchyard_frame");
    if (!render) CAMLreturn(1);
    first = caml_callback2(*render, Val_int(-1), Val_int(-1));
    second = caml_callback2(*render, Val_int(320), Val_int(145));
    restored = caml_callback2(*render, Val_int(320), Val_int(145));
    if (caml_string_length(first) != FRAME_BYTES ||
        caml_string_length(second) != FRAME_BYTES ||
        caml_string_length(restored) != FRAME_BYTES ||
        !memcmp(Bytes_val(first), Bytes_val(second), FRAME_BYTES) ||
        memcmp(Bytes_val(first), Bytes_val(restored), FRAME_BYTES)) CAMLreturn(1);
    if (fwrite(Bytes_val(first), 1, FRAME_BYTES, stdout) != FRAME_BYTES ||
        fwrite(Bytes_val(second), 1, FRAME_BYTES, stdout) != FRAME_BYTES) CAMLreturn(1);
    CAMLreturn(0);
}

int main(int argc, char **argv) {
    (void)argc;
    caml_startup(argv);
    return check_window() || check();
}
