#include <android/input.h>
#include <android/looper.h>
#include <android/native_activity.h>
#include <android/native_window.h>
#include <caml/callback.h>
#include <caml/memory.h>
#include <stdlib.h>
#include <string.h>

enum { WIDTH = 360, HEIGHT = 600 };
static const value *frame;

typedef struct {
    ANativeWindow *window;
    AInputQueue *queue;
    int left, top, width, height;
} Host;

static void draw(Host *host, int x, int y)
{
    CAMLparam0();
    CAMLlocal1(pixels);
    pixels = caml_callback2_exn(*frame, Val_int(x), Val_int(y));
    if (Is_exception_result(pixels) || !Is_block(pixels) ||
        Tag_val(pixels) != String_tag || caml_string_length(pixels) != WIDTH * HEIGHT * 4)
        CAMLreturn0;

    ANativeWindow_Buffer buffer;
    if (ANativeWindow_lock(host->window, &buffer, NULL) != 0)
        CAMLreturn0;

    // Use the same integer viewport for presentation and inverse touch mapping.
    int unit = buffer.width / 3;
    if (unit > buffer.height / 5) unit = buffer.height / 5;
    host->width = 3 * unit;
    host->height = 5 * unit;
    host->left = (buffer.width - host->width) / 2;
    host->top = (buffer.height - host->height) / 2;

    uint32_t *dst = buffer.bits;
    for (int row = 0; row < buffer.height; ++row) {
        for (int col = 0; col < buffer.width; ++col)
            dst[col] = 0xff000000;
        int v = row - host->top;
        if (v >= 0 && v < host->height) {
            const unsigned char *src = Bytes_val(pixels) + 4 * WIDTH * (v * HEIGHT / host->height);
            for (int u = 0; u < host->width; ++u)
                memcpy(&dst[host->left + u], src + 4 * (u * WIDTH / host->width), 4);
        }
        dst += buffer.stride;
    }
    ANativeWindow_unlockAndPost(host->window);
    CAMLreturn0;
}

static void redraw(ANativeActivity *activity, ANativeWindow *window)
{
    Host *host = activity->instance;
    if (host->window == window) draw(host, -1, -1);
}

static void created(ANativeActivity *activity, ANativeWindow *window)
{
    Host *host = activity->instance;
    if (ANativeWindow_setBuffersGeometry(window, 0, 0, WINDOW_FORMAT_RGBA_8888) == 0) {
        host->window = window;
        redraw(activity, window);
    }
}

static void destroyed(ANativeActivity *activity, ANativeWindow *window)
{
    Host *host = activity->instance;
    if (host->window == window) host->window = NULL;
}

static int input(int fd, int events, void *data)
{
    Host *host = data;
    AInputEvent *event;
    while (AInputQueue_getEvent(host->queue, &event) >= 0) {
        if (AInputQueue_preDispatchEvent(host->queue, event)) continue;
        int motion = AInputEvent_getType(event) == AINPUT_EVENT_TYPE_MOTION;
        if (motion && host->window && AMotionEvent_getAction(event) == AMOTION_EVENT_ACTION_UP) {
            float x = AMotionEvent_getX(event, 0) - host->left;
            float y = AMotionEvent_getY(event, 0) - host->top;
            if (x >= 0 && x < host->width && y >= 0 && y < host->height)
                draw(host, (int)x * WIDTH / host->width, (int)y * HEIGHT / host->height);
        }
        AInputQueue_finishEvent(host->queue, event, motion);
    }
    return 1;
}

static void attach(ANativeActivity *activity, AInputQueue *queue)
{
    Host *host = activity->instance;
    host->queue = queue;
    AInputQueue_attachLooper(queue, ALooper_forThread(), ALOOPER_POLL_CALLBACK, input, host);
}

static void detach(ANativeActivity *activity, AInputQueue *queue)
{
    Host *host = activity->instance;
    AInputQueue_detachLooper(queue);
    host->queue = NULL;
}

static void dispose(ANativeActivity *activity)
{
    Host *host = activity->instance;
    if (host->queue) detach(activity, host->queue);
    free(host);
}

void ANativeActivity_onCreate(ANativeActivity *activity, void *state, size_t size)
{
    // NativeActivity callbacks and the attached input queue share the main thread.
    // Only the runtime survives activity recreation.
    static int started;
    if (!started) {
        static char *argv[] = { "switchyard", NULL };
        caml_startup(argv);
        started = 1;
        frame = caml_named_value("switchyard_frame");
    }
    if (!frame || !(activity->instance = calloc(1, sizeof(Host)))) {
        ANativeActivity_finish(activity);
        return;
    }
    ANativeActivityCallbacks *callbacks = activity->callbacks;
    callbacks->onNativeWindowCreated = created;
    callbacks->onNativeWindowResized = redraw;
    callbacks->onNativeWindowRedrawNeeded = redraw;
    callbacks->onNativeWindowDestroyed = destroyed;
    callbacks->onInputQueueCreated = attach;
    callbacks->onInputQueueDestroyed = detach;
    callbacks->onDestroy = dispose;
}
