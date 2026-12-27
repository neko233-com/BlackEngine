// Single owner, single fixed Wang image. Only draw data crosses the JS boundary.
use std::cell::RefCell;
use wang_core::{host::BufferHost, value::Value, Vm};
use Value::{Float as F, Int as I};

#[link(wasm_import_module = "env")]
extern "C" {
    fn report(ptr: *const u8, size: usize);
}
fn error(msg: &str) {
    unsafe {
        report(msg.as_ptr(), msg.len());
    }
}
struct Game {
    vm: Vm<BufferHost>,
    player: Value,
    input: String,
    present: String,
    preview: Option<String>,
    frame: Vec<u8>,
}
thread_local! {
    static SESSION: RefCell<Option<Game>> = const { RefCell::new(None) };
    static IMAGE: RefCell<Vec<u8>> = const { RefCell::new(Vec::new()) };
}
#[no_mangle]
pub extern "C" fn reserve(size: usize) -> *mut u8 {
    IMAGE.with(|v| {
        let mut v = v.borrow_mut();
        v.resize(size, 0);
        v.as_mut_ptr()
    })
}
fn field(obj: &Value, key: &str) -> Result<Value, String> {
    if let Value::Obj(v) = obj {
        if let Some((_, value)) = v.borrow().fields.iter().find(|(k, _)| k == key) {
            return Ok(value.clone());
        }
    }
    Err(format!("Missing Wang field {key}"))
}
impl Game {
    fn start(lang: i32) -> Result<Self, String> {
        let mut vm = Vm::new(BufferHost::new());
        let image = IMAGE.with(|v| v.take());
        vm.load_hybrid_module(&image).map_err(|e| e.message)?;
        let exports = vm.hybrid_exports();
        let export = |key: &str| {
            let suffix = format!(".{key}");
            let mut found = exports
                .iter()
                .filter(|s| s.as_str() == key || s.ends_with(&suffix));
            match (found.next(), found.next()) {
                (Some(name), None) => Ok(name.clone()),
                _ => Err(format!("Expected unique Wang export {key}")),
            }
        };
        let player = vm
            .call_hybrid_export(&export("Boot")?, &[I(lang.into())])
            .map_err(|e| e.message)?;
        Ok(Self {
            vm,
            player,
            input: export("Input")?,
            present: export("Present")?,
            preview: export("DisplayPreview").ok(),
            frame: Vec::new(),
        })
    }
    fn paint(&mut self, ticks: i32) -> Result<(), String> {
        self.vm
            .call_hybrid_export(&self.present, &[self.player.clone(), I(ticks.into()), I(0)])
            .map_err(|e| e.message)?;
        Self::packet(&self.player, &mut self.frame)
    }
    fn packet(player: &Value, out: &mut Vec<u8>) -> Result<(), String> {
        out.clear();
        out.resize(16, 0);
        for (index, list) in [
            field(player, "ops")?,
            field(&field(player, "s")?, "poses")?,
            field(player, "labels")?,
        ]
        .into_iter()
        .enumerate()
        {
            let items = match list {
                Value::List(v) | Value::Array(v) => v,
                _ => return Err("Expected a display list".into()),
            };
            let items = items.borrow();
            out[index * 4..index * 4 + 4].copy_from_slice(&items.len().to_le_bytes());
            for value in items.iter() {
                match value {
                    F(n) if index != 2 && n.is_finite() => out.extend(n.to_le_bytes()),
                    Value::Str(s) if index == 2 => {
                        out.extend(s.len().to_le_bytes());
                        out.extend(s.as_bytes())
                    }
                    _ => return Err("Invalid display data".into()),
                }
            }
        }
        Ok(())
    }
}
// Optional project-owned warmup frames. Keep the live Player and its pending
// input/audio untouched. Zero means the project did not opt in.
#[no_mangle]
pub extern "C" fn preview(lang: i32, phase: i32) -> i32 {
    SESSION.with(|s| {
        let mut session = s.borrow_mut();
        let Some(g) = session.as_mut() else { return -1 };
        let Some(entry) = &g.preview else { return 0 };
        let result =
            g.vm.call_hybrid_export(entry, &[I(lang.into()), I(phase.into())])
                .map_err(|e| e.message)
                .and_then(|player| Game::packet(&player, &mut g.frame));
        match result {
            Ok(()) => g.frame.len() as i32,
            Err(e) => {
                error(&e);
                -1
            }
        }
    })
}
#[no_mangle]
pub extern "C" fn boot(lang: i32) -> usize {
    std::panic::set_hook(Box::new(|p| error(&p.to_string())));
    match Game::start(lang) {
        Ok(game) => {
            SESSION.with(|s| s.replace(Some(game)));
            1
        }
        Err(e) => {
            error(&e);
            0
        }
    }
}
#[no_mangle]
pub extern "C" fn input(kind: i32, id: i32, x: f64, y: f64) -> usize {
    SESSION.with(|s| {
        let mut session = s.borrow_mut();
        let Some(g) = session.as_mut() else { return 0 };
        match g.vm.call_hybrid_export(
            &g.input,
            &[g.player.clone(), I(kind.into()), I(id.into()), F(x), F(y)],
        ) {
            Ok(_) => 1,
            Err(e) => {
                error(&e.message);
                0
            }
        }
    })
}
#[no_mangle]
pub extern "C" fn present(ticks: i32) -> usize {
    SESSION.with(|s| {
        let mut session = s.borrow_mut();
        let Some(g) = session.as_mut() else { return 0 };
        match g.paint(ticks) {
            Ok(()) => g.frame.len(),
            Err(e) => {
                error(&e);
                0
            }
        }
    })
}
#[no_mangle]
pub extern "C" fn frame() -> usize {
    SESSION.with(|s| s.borrow().as_ref().map_or(0, |g| g.frame.as_ptr() as usize))
}
