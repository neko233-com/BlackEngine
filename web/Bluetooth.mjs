// Web Bluetooth host for a single, explicitly selected GATT peripheral.
// No service discovery or writes before the caller asks for them.
export class BluetoothLink {
  #device
  #rx
  #tx
  #lost
  #changed
  #epoch = 0
  #opening = false
  #ready = false

  get supported() { return !!(globalThis.isSecureContext && navigator.bluetooth?.requestDevice) }
  get connected() { return this.#ready && !!this.#device?.gatt?.connected }
  get writable() { return this.connected && !!this.#tx }

  async open(profile, onReport, onLost) {
    if (!this.supported) throw new Error('bluetooth-unavailable')
    if (this.#opening || this.#device) throw new Error('bluetooth-busy')
    const epoch = ++this.#epoch
    this.#opening = true
    const current = () => {
      if (epoch !== this.#epoch) throw new Error('bluetooth-cancelled')
    }
    try {
      const dev = await navigator.bluetooth.requestDevice({filters: [{services: [profile.service]}]})
      current()
      this.#device = dev
      this.#lost = () => {
        if (epoch !== this.#epoch) return
        this.close()
        onLost()
      }
      dev.addEventListener('gattserverdisconnected', this.#lost)
      const server = await dev.gatt.connect()
      if (epoch !== this.#epoch && this.#device !== dev) server.disconnect()
      current()
      const service = await server.getPrimaryService(profile.service)
      current()
      const rx = await service.getCharacteristic(profile.input)
      current()
      if (!rx.properties.notify && !rx.properties.indicate) throw new Error('notifications-unavailable')
      if (profile.output) {
        const tx = await service.getCharacteristic(profile.output).catch(() => null)
        current()
        if (tx?.properties.write || tx?.properties.writeWithoutResponse) this.#tx = tx
      }
      this.#rx = rx
      this.#changed = event => {
        const v = event.target.value
        if (epoch === this.#epoch && v && v.byteLength <= 512) {
          onReport(new Uint8Array(v.buffer, v.byteOffset, v.byteLength).slice())
        }
      }
      rx.addEventListener('characteristicvaluechanged', this.#changed)
      await rx.startNotifications()
      current()
      this.#ready = true
    } catch (error) {
      if (epoch === this.#epoch) this.close()
      throw error
    } finally {
      if (epoch === this.#epoch) this.#opening = false
    }
  }

  async write(packet) {
    if (!this.writable || !(packet instanceof Uint8Array) || !packet.length || packet.length > 20)
      throw new Error('invalid-bluetooth-write')
    const tx = this.#tx
    if (tx.properties.write) await tx.writeValueWithResponse(packet)
    else await tx.writeValueWithoutResponse(packet)
  }

  close() {
    this.#epoch++
    this.#ready = this.#opening = false
    this.#rx?.removeEventListener('characteristicvaluechanged', this.#changed)
    this.#device?.removeEventListener('gattserverdisconnected', this.#lost)
    if (this.#device?.gatt?.connected) this.#device.gatt.disconnect()
    this.#rx = this.#tx = this.#device = this.#lost = this.#changed = undefined
  }
}
