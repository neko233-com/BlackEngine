// Web texture upload lifecycle: latest-wins async swaps, old texture disposal
// and generation counters shared by WebGPU and WebGL2 player paths.

function destroyItem(destroy, item) {
  if (!item) return;
  try { destroy(item); } catch { /* destruction must not break frame flow */ }
}

export function createTextureRuntime({ upload, destroy, onSwap } = {}) {
  if (typeof upload !== 'function') throw new Error('Texture runtime requires upload');
  const dispose = typeof destroy === 'function' ? destroy : () => {};
  let current = null;
  let generation = 0;
  let pending = 0;
  let destroyed = false;
  let reloads = 0;
  let rejected = 0;
  let version = '';

  function publish(next, label, notify) {
    const previous = current;
    current = next;
    generation += 1;
    reloads += 1;
    version = String(label ?? generation);
    if (notify && typeof onSwap === 'function') {
      onSwap(current, previous, { generation, version, reloads });
    }
    destroyItem(dispose, previous);
    return true;
  }

  async function swap(decoded, label = '', notify = true) {
    if (destroyed) return false;
    const token = ++pending;
    let next;
    try {
      next = await upload(decoded);
    } catch (error) {
      rejected += 1;
      throw error;
    }
    if (destroyed || token !== pending) {
      destroyItem(dispose, next);
      return false;
    }
    return publish(next, label, notify);
  }

  function replace(next, label = '', notify = true) {
    if (destroyed) {
      destroyItem(dispose, next);
      return false;
    }
    pending += 1;
    return publish(next, label, notify);
  }

  function close() {
    if (destroyed) return;
    destroyed = true;
    pending += 1;
    const old = current;
    current = null;
    destroyItem(dispose, old);
  }

  return {
    swap,
    replace,
    close,
    get current() { return current; },
    get generation() { return generation; },
    get version() { return version; },
    stats() { return { generation, reloads, rejected, destroyed, pending, version }; },
  };
}
