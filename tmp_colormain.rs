fn main() {
    let path = std::env::args().nth(1).unwrap();
    let img = image::open(&path).unwrap().to_rgba8();
    let (w, h) = img.dimensions();
    let mut map = std::collections::HashMap::<[u8;3], u32>::new();
    for p in img.pixels() {
        if p.0[3] < 128 { continue; }
        *map.entry([p.0[0], p.0[1], p.0[2]]).or_insert(0) += 1;
    }
    let mut v: Vec<_> = map.into_iter().collect();
    v.sort_by(|a,b| b.1.cmp(&a.1));
    for (rgb, n) in v.into_iter().take(20) {
        println!("#{:02X}{:02X}{:02X} {}", rgb[0], rgb[1], rgb[2], n);
    }
    println!("size {}x{}", w, h);
}
