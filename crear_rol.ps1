# Laboratorio 03 -> 04. CRUD Rol, ESLint, unitarias y CI. Version 3.
# DTO siguiendo Lab 01: IsOptional y PartialType.
# Para un Rol instalado con v2, usar -ActualizarDto (solo modifica los DTO).
# Ejecutar desde la raiz del repositorio en la rama desarrollo.
# No modifica la base de datos, no inicia Docker y no realiza commits ni push.
[CmdletBinding()]
param([string]$Raiz = (Get-Location).Path, [switch]$SoloGenerar, [switch]$ActualizarDto)
$ErrorActionPreference = 'Stop'
$Raiz = (Resolve-Path $Raiz).Path
$backend = Join-Path $Raiz 'backend'
$src = Join-Path $backend 'src'
$rol = Join-Path $src 'rol'
$app = Join-Path $src 'app.module.ts'
$ci = Join-Path $Raiz '.github\workflows\ci.yml'
$package = Join-Path $backend 'package.json'
$schema = Join-Path $Raiz 'database\01_schema.sql'
$utf8 = New-Object System.Text.UTF8Encoding($false)
function Guardar([string]$Ruta, [string]$Contenido) {
    [System.IO.File]::WriteAllText($Ruta, ($Contenido.TrimEnd() + "`n"), $utf8)
}
function Ejecutar-Npm([string[]]$Argumentos) {
    & npm @Argumentos
    if ($LASTEXITCODE -ne 0) { throw "Fallo npm $($Argumentos -join ' '). Revise la salida." }
}
# DTO compartidos por la instalacion nueva y la actualizacion de v2.
$dtoCrear = @'
import { IsBoolean, IsNotEmpty, IsOptional, IsString, MaxLength } from 'class-validator';

export class CreateRolDto {
  @IsString()
  @IsNotEmpty()
  @MaxLength(50)
  nombre!: string;

  @IsOptional()
  @IsString()
  @MaxLength(255)
  descripcion?: string | null;

  @IsOptional()
  @IsBoolean()
  estado?: boolean;
}
'@
$dtoActualizar = @'
import { PartialType } from '@nestjs/mapped-types';
import { CreateRolDto } from './create-rol.dto';

export class UpdateRolDto extends PartialType(CreateRolDto) {}
'@
Write-Host '1/5 Comprobando proyecto y esquema original del Laboratorio 01...'
foreach ($ruta in @($app,$ci,$package,$schema,(Join-Path $backend 'package-lock.json'),(Join-Path $src 'persona\persona.service.spec.ts'))) {
    if (-not (Test-Path -LiteralPath $ruta -PathType Leaf)) { throw "Falta: $ruta" }
}
$branch = & git -C $Raiz branch --show-current
if ($LASTEXITCODE -ne 0 -or $branch -ne 'desarrollo') { throw 'Ejecute en la rama desarrollo.' }
# Verificar las dependencias que exige el patron DTO del Laboratorio 01.
$pkgInicial = [IO.File]::ReadAllText($package) | ConvertFrom-Json
foreach ($dep in @('class-validator','class-transformer','@nestjs/mapped-types')) {
    if (-not $pkgInicial.dependencies.PSObject.Properties[$dep]) {
        throw "Falta $dep en dependencies. Revise el Laboratorio 01; no se modificaron archivos."
    }
}
if (Test-Path -LiteralPath (Join-Path $src 'auth')) { throw 'Este script es previo a instalar el laboratorio 04.' }
if ($ActualizarDto) {
    # Modo explicito para quienes ya ejecutaron v2. No toca servicio, pruebas, CI ni package.json.
    $rutaCrear = Join-Path $rol 'dto/create-rol.dto.ts'
    $rutaActualizar = Join-Path $rol 'dto/update-rol.dto.ts'
    foreach ($ruta in @($rutaCrear,$rutaActualizar,(Join-Path $rol 'rol.service.ts'),(Join-Path $rol 'rol.service.spec.ts'))) {
        if (-not (Test-Path -LiteralPath $ruta -PathType Leaf)) { throw "Falta $ruta. Use el modo normal para crear Rol." }
    }
    if (-not $pkgInicial.scripts.'test:unit:rol' -or -not $pkgInicial.scripts.lint -or -not $pkgInicial.scripts.build) { throw 'Faltan scripts de la instalacion v2. Revise package.json.' }
    $anteriorCrear = @'
import { IsBoolean, IsNotEmpty, IsOptional, IsString, MaxLength, ValidateIf } from 'class-validator';

export class CreateRolDto {
  @IsString()
  @IsNotEmpty()
  @MaxLength(50)
  nombre!: string;

  @IsOptional()
  @IsString()
  @MaxLength(255)
  descripcion?: string | null;

  @ValidateIf((_obj: unknown, value: unknown) => value !== undefined)
  @IsBoolean()
  estado?: boolean;
}
'@
    $anteriorActualizar = @'
import { IsBoolean, IsNotEmpty, IsOptional, IsString, MaxLength, ValidateIf } from 'class-validator';

export class UpdateRolDto {
  @ValidateIf((_obj: unknown, value: unknown) => value !== undefined)
  @IsString()
  @IsNotEmpty()
  @MaxLength(50)
  nombre?: string;

  @IsOptional()
  @IsString()
  @MaxLength(255)
  descripcion?: string | null;

  @ValidateIf((_obj: unknown, value: unknown) => value !== undefined)
  @IsBoolean()
  estado?: boolean;
}
'@
    function Normalizar-Texto([string]$Texto) { return ($Texto.Replace("`r`n","`n").TrimEnd()) }
    $originalCrear = [IO.File]::ReadAllText($rutaCrear)
    $originalActualizar = [IO.File]::ReadAllText($rutaActualizar)
    if ((Normalizar-Texto $originalCrear) -cne (Normalizar-Texto $anteriorCrear) -and (Normalizar-Texto $originalCrear) -cne (Normalizar-Texto $dtoCrear)) {
        throw 'CreateRolDto contiene cambios distintos de v2/v3. No se sobrescribira; revise manualmente.'
    }
    if ((Normalizar-Texto $originalActualizar) -cne (Normalizar-Texto $anteriorActualizar) -and (Normalizar-Texto $originalActualizar) -cne (Normalizar-Texto $dtoActualizar)) {
        throw 'UpdateRolDto contiene cambios distintos de v2/v3. No se sobrescribira; revise manualmente.'
    }
    try {
        Guardar $rutaCrear $dtoCrear
        Guardar $rutaActualizar $dtoActualizar
    } catch {
        [IO.File]::WriteAllText($rutaCrear,$originalCrear,$utf8)
        [IO.File]::WriteAllText($rutaActualizar,$originalActualizar,$utf8)
        throw
    }
    if (-not $SoloGenerar) {
        Write-Host 'Validando ESLint, unitarias de Rol y compilacion...'
        Push-Location $backend
        try {
            if (-not (Test-Path 'node_modules')) { Ejecutar-Npm @('ci') }
            Ejecutar-Npm @('run','lint')
            Ejecutar-Npm @('run','test:unit:rol')
            Ejecutar-Npm @('run','build')
        } finally { Pop-Location }
    } else { Write-Host 'Validaciones omitidas por -SoloGenerar.' }
    Write-Host 'DTO actualizados. No se modifico CI ni se realizo commit o push.'
    & git -C $Raiz status --short
    return
}
$dirty = & git -C $Raiz status --porcelain --untracked-files=no
if ($LASTEXITCODE -ne 0 -or $dirty) { throw 'Hay cambios versionados pendientes. Confirme o resguarde antes de continuar.' }
if (Test-Path -LiteralPath $rol) { throw 'Ya existe src/rol. Para una instalacion v2 use -ActualizarDto. No se sobrescribira.' }
$sql = [IO.File]::ReadAllText($schema)
$tabla = [regex]::Match($sql, '(?is)\bCREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?(?:(?:"?public"?)\s*\.\s*)?"?rol"?\s*\((.*?)\)\s*;')
if (-not $tabla.Success) { throw 'No se encontro CREATE TABLE rol en database/01_schema.sql. Revise el esquema.' }
$def = $tabla.Groups[1].Value
foreach ($pat in @('(?i)\b"?id_rol"?\s+uuid\b','(?i)\b"?nombre"?\s+(?:varchar|character\s+varying)\s*\(50\)','(?i)\b"?descripcion"?\s+(?:varchar|character\s+varying)\s*\(255\)','(?i)\b"?estado"?\s+boolean\b')) {
    if ($def -notmatch $pat) { throw "La tabla rol no coincide con el modelo de Laboratorio 01: $pat" }
}
# Verificar configuracion inicial sin modificar TypeORM ni la base.
$appOriginal = [IO.File]::ReadAllText($app)
if ($appOriginal -match '\bRolModule\b' -or $appOriginal -notmatch '\bautoLoadEntities\s*:\s*true\b' -or $appOriginal -notmatch '\bsynchronize\s*:\s*false\b') { throw 'AppModule no coincide con la configuracion inicial esperada; revisar manualmente.' }
$rxImport = [regex]'(?s)(@Module\s*\(\s*\{.*?\bimports\s*:\s*\[)'
if (-not $rxImport.IsMatch($appOriginal)) { throw 'No se encontro imports de AppModule.' }
$appNuevo = "import { RolModule } from './rol/rol.module';`n" + $rxImport.Replace($appOriginal, '${1}RolModule, ', 1)
$pkgOriginal = [IO.File]::ReadAllText($package)
$pkg = $pkgOriginal | ConvertFrom-Json
if (-not $pkg.scripts.test -or -not $pkg.scripts.lint -or -not $pkg.scripts.build) { throw 'Faltan scripts test, lint o build del Lab 03.' }
if (-not $pkg.scripts.'test:integration') { throw 'Falta test:integration del Lab 03. No se modificara el pipeline.' }
# Conservar test:unit y test:integration existentes; no exigir su sintaxis exacta.
$unitRol = 'npm test -- --runInBand --runTestsByPath src/rol/rol.service.spec.ts'
if ($pkg.scripts.'test:unit:rol') { throw 'Ya existe test:unit:rol. Revise package.json antes de continuar.' }
$ciOriginal = [IO.File]::ReadAllText($ci)
if ($ciOriginal -notmatch '(?m)^  validar-backend:\s*$' -or $ciOriginal -notmatch '(?m)^  integracion-postgresql:\s*$') { throw 'No se encontraron los dos jobs del Lab 03.' }
# Agregar un step independiente antes del build de validar-backend.
# Conservar literalmente el comando previo de pruebas y el segundo job.
$jobRegex = [regex]'(?ms)^  validar-backend:[^\r\n]*\r?\n.*?(?=^  [\w-]+:\s*(?:\r?\n|$)|\z)'
$job = $jobRegex.Match($ciOriginal)
if (-not $job.Success) { throw 'No se pudo identificar validar-backend.' }
$buildRegex = [regex]'(?m)^(?<indent> +)- name:[^\r\n]*\r?\n\k<indent>  run:[ \t]*npm run build[ \t]*\r?$'
$build = $buildRegex.Matches($job.Value)
if ($build.Count -ne 1) { throw 'No se identifico el step npm run build en validar-backend. No se escribieron archivos.' }
if ($job.Value -match 'test:unit:rol') { throw 'CI ya contiene test:unit:rol. No se duplicara.' }
$indent = $build[0].Groups['indent'].Value
$nl = if ($ciOriginal.Contains("`r`n")) { "`r`n" } else { "`n" }
$step = $indent + '- name: Pruebas unitarias y cobertura de Rol' + $nl + $indent + '  run: npm run test:unit:rol -- --coverage --collectCoverageFrom=src/rol/rol.service.ts --coverageDirectory=coverage/rol' + $nl
$jobNuevo = $job.Value.Insert($build[0].Index, $step)
$ciNuevo = $ciOriginal.Substring(0,$job.Index) + $jobNuevo + $ciOriginal.Substring($job.Index + $job.Length)
Write-Host '2/5 Generando modulo, entidad, DTO, servicio, controlador y pruebas...'
$archivos = @{}
$archivos['entities/rol.entity.ts'] = @'
import { Column, Entity, PrimaryGeneratedColumn } from 'typeorm';

@Entity('rol')
export class Rol {
  @PrimaryGeneratedColumn('uuid')
  id_rol!: string;

  @Column({ type: 'varchar', length: 50, unique: true })
  nombre!: string;

  @Column({ type: 'varchar', length: 255, nullable: true })
  descripcion!: string | null;

  @Column({ type: 'boolean', default: true })
  estado!: boolean;
}
'@

$archivos['dto/create-rol.dto.ts'] = $dtoCrear

$archivos['dto/update-rol.dto.ts'] = $dtoActualizar

$archivos['rol.service.ts'] = @'
import { BadRequestException, ConflictException, Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { QueryFailedError, Repository } from 'typeorm';
import { CreateRolDto } from './dto/create-rol.dto';
import { UpdateRolDto } from './dto/update-rol.dto';
import { Rol } from './entities/rol.entity';

@Injectable()
export class RolService {
  constructor(@InjectRepository(Rol) private readonly rolRepository: Repository<Rol>) {}

  // IsOptional/PartialType omiten null; el servicio conserva las restricciones NOT NULL.
  private validar(dto: CreateRolDto | UpdateRolDto, nuevo: boolean): void {
    if (!dto || typeof dto !== 'object' || Array.isArray(dto)) {
      throw new BadRequestException('Datos de rol invalidos');
    }
    if (Object.keys(dto).some((campo) => !['nombre', 'descripcion', 'estado'].includes(campo))) {
      throw new BadRequestException('Campo no permitido');
    }
    if (nuevo || dto.nombre !== undefined) {
      if (typeof dto.nombre !== 'string' || !dto.nombre.trim() || dto.nombre.length > 50) {
        throw new BadRequestException('Nombre obligatorio: maximo 50 caracteres');
      }
    }
    if (dto.descripcion !== undefined && dto.descripcion !== null &&
        (typeof dto.descripcion !== 'string' || dto.descripcion.length > 255)) {
      throw new BadRequestException('Descripcion: maximo 255 caracteres');
    }
    if (dto.estado !== undefined && typeof dto.estado !== 'boolean') {
      throw new BadRequestException('Estado debe ser booleano');
    }
  }

  private traducirError(error: unknown): never {
    if (error instanceof QueryFailedError) {
      const codigo = (error.driverError as { code?: string }).code;
      if (codigo === '23505') throw new ConflictException('Nombre de rol duplicado');
      if (codigo === '23503') throw new ConflictException('Rol referenciado; desactivelo en lugar de eliminarlo');
    }
    throw error;
  }

  async create(dto: CreateRolDto): Promise<Rol> {
    this.validar(dto, true);
    const rol = this.rolRepository.create({
      nombre: dto.nombre, descripcion: dto.descripcion ?? null, estado: dto.estado ?? true,
    });
    try {
      return await this.rolRepository.save(rol);
    } catch (error) {
      return this.traducirError(error);
    }
  }

  findAll(): Promise<Rol[]> {
    return this.rolRepository.find();
  }

  async findOne(id: string): Promise<Rol> {
    const rol = await this.rolRepository.findOneBy({ id_rol: id });
    if (!rol) throw new NotFoundException('Registro no encontrado');
    return rol;
  }

  async update(id: string, dto: UpdateRolDto): Promise<Rol> {
    this.validar(dto, false);
    const rol = await this.findOne(id);
    if (dto.nombre !== undefined) rol.nombre = dto.nombre;
    if (dto.descripcion !== undefined) rol.descripcion = dto.descripcion;
    if (dto.estado !== undefined) rol.estado = dto.estado;
    try {
      return await this.rolRepository.save(rol);
    } catch (error) {
      return this.traducirError(error);
    }
  }

  async remove(id: string): Promise<void> {
    const rol = await this.findOne(id);
    try {
      await this.rolRepository.remove(rol);
    } catch (error) {
      return this.traducirError(error);
    }
  }
}
'@

$archivos['rol.controller.ts'] = @'
import { Body, Controller, Delete, Get, HttpCode, HttpStatus, Param, ParseUUIDPipe, Patch, Post } from '@nestjs/common';
import { CreateRolDto } from './dto/create-rol.dto';
import { UpdateRolDto } from './dto/update-rol.dto';
import { RolService } from './rol.service';

@Controller('rol')
export class RolController {
  constructor(private readonly rolService: RolService) {}

  @Post()
  create(@Body() dto: CreateRolDto) {
    return this.rolService.create(dto);
  }

  @Get()
  findAll() {
    return this.rolService.findAll();
  }

  @Get(':id')
  findOne(@Param('id', ParseUUIDPipe) id: string) {
    return this.rolService.findOne(id);
  }

  @Patch(':id')
  update(@Param('id', ParseUUIDPipe) id: string, @Body() dto: UpdateRolDto) {
    return this.rolService.update(id, dto);
  }

  @Delete(':id')
  @HttpCode(HttpStatus.NO_CONTENT)
  remove(@Param('id', ParseUUIDPipe) id: string) {
    return this.rolService.remove(id);
  }
}
'@

$archivos['rol.module.ts'] = @'
import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { Rol } from './entities/rol.entity';
import { RolController } from './rol.controller';
import { RolService } from './rol.service';

@Module({
  imports: [TypeOrmModule.forFeature([Rol])],
  controllers: [RolController],
  providers: [RolService],
  exports: [RolService],
})
export class RolModule {}
'@

$archivos['rol.service.spec.ts'] = @'
import { beforeEach, describe, expect, it, jest } from '@jest/globals';
import { BadRequestException, ConflictException, NotFoundException } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { QueryFailedError } from 'typeorm';
import { Rol } from './entities/rol.entity';
import { RolService } from './rol.service';

const id = 'a9731641-07bc-4603-910d-a7fe4817ec54';
const ejemplo = (): Rol => ({ id_rol: id, nombre: 'LECTOR', descripcion: null, estado: true });
const errorDb = (code: string) => new QueryFailedError('SQL de prueba', [], Object.assign(new Error('Simulado'), { code }));
const crearRepo = () => ({
  create: jest.fn<(dto: Partial<Rol>) => Rol>(),
  save: jest.fn<(rol: Rol) => Promise<Rol>>(),
  find: jest.fn<() => Promise<Rol[]>>(),
  findOneBy: jest.fn<(where: { id_rol: string }) => Promise<Rol | null>>(),
  remove: jest.fn<(rol: Rol) => Promise<Rol>>(),
});

describe('RolService - unitarias con mocks', () => {
  let repo: ReturnType<typeof crearRepo>;
  let service: RolService;
  beforeEach(async () => {
    repo = crearRepo();
    const modulo = await Test.createTestingModule({
      providers: [RolService, { provide: getRepositoryToken(Rol), useValue: repo }],
    }).compile();
    service = modulo.get(RolService);
  });

  it('R01: crea y guarda rol con valores por defecto', async () => {
    const rol = ejemplo();
    repo.create.mockReturnValue(rol);
    repo.save.mockResolvedValue(rol);
    expect(await service.create({ nombre: 'LECTOR' })).toEqual(rol);
    expect(repo.create).toHaveBeenCalledWith({ nombre: 'LECTOR', descripcion: null, estado: true });
    expect(repo.save).toHaveBeenCalledWith(rol);
    expect(repo.save).toHaveBeenCalledTimes(1);
  });
  it('R02: traduce nombre duplicado a ConflictException', async () => {
    repo.create.mockReturnValue(ejemplo());
    repo.save.mockRejectedValue(errorDb('23505'));
    await expect(service.create({ nombre: 'LECTOR' })).rejects.toThrow(ConflictException);
  });
  it('R03: lista los roles', async () => {
    repo.find.mockResolvedValue([ejemplo()]);
    expect(await service.findAll()).toEqual([ejemplo()]);
    expect(repo.find).toHaveBeenCalledTimes(1);
  });
  it('R04: devuelve lista vacia', async () => {
    repo.find.mockResolvedValue([]);
    expect(await service.findAll()).toEqual([]);
  });
  it('R05: busca por UUID', async () => {
    repo.findOneBy.mockResolvedValue(ejemplo());
    expect(await service.findOne(id)).toEqual(ejemplo());
    expect(repo.findOneBy).toHaveBeenCalledWith({ id_rol: id });
  });
  it('R06: rol inexistente', async () => {
    repo.findOneBy.mockResolvedValue(null);
    await expect(service.findOne(id)).rejects.toThrow(NotFoundException);
    expect(repo.findOneBy).toHaveBeenCalledWith({ id_rol: id });
  });
  it('R07: actualiza descripcion y desactiva el rol', async () => {
    repo.findOneBy.mockResolvedValue(ejemplo());
    repo.save.mockImplementation(async (rol) => rol);
    const resultado = await service.update(id, { descripcion: 'Lectura', estado: false });
    expect(resultado).toEqual({ ...ejemplo(), descripcion: 'Lectura', estado: false });
    expect(repo.save).toHaveBeenCalledWith(resultado);
  });
  it('R08: no actualiza un rol inexistente', async () => {
    repo.findOneBy.mockResolvedValue(null);
    await expect(service.update(id, { estado: false })).rejects.toThrow(NotFoundException);
    expect(repo.save).not.toHaveBeenCalled();
  });
  it('R09: elimina un rol existente', async () => {
    const rol = ejemplo();
    repo.findOneBy.mockResolvedValue(rol);
    repo.remove.mockResolvedValue(rol);
    await expect(service.remove(id)).resolves.toBeUndefined();
    expect(repo.remove).toHaveBeenCalledWith(rol);
  });
  it('R10: no elimina un rol inexistente', async () => {
    repo.findOneBy.mockResolvedValue(null);
    await expect(service.remove(id)).rejects.toThrow(NotFoundException);
    expect(repo.remove).not.toHaveBeenCalled();
  });
  it('R11: rechaza eliminar un rol referenciado', async () => {
    repo.findOneBy.mockResolvedValue(ejemplo());
    repo.remove.mockRejectedValue(errorDb('23503'));
    await expect(service.remove(id)).rejects.toThrow(ConflictException);
  });
  it('R12: rechaza nombre vacio o demasiado largo', async () => {
    await expect(service.create({ nombre: ' ' })).rejects.toThrow(BadRequestException);
    await expect(service.create({ nombre: 'x'.repeat(51) })).rejects.toThrow(BadRequestException);
    expect(repo.create).not.toHaveBeenCalled();
  });
  it('R13: rechaza descripcion demasiado larga', async () => {
    await expect(service.create({ nombre: 'LECTOR', descripcion: 'x'.repeat(256) })).rejects.toThrow(BadRequestException);
    expect(repo.save).not.toHaveBeenCalled();
  });
  it('R14: rechaza nombre duplicado al actualizar', async () => {
    repo.findOneBy.mockResolvedValue(ejemplo());
    repo.save.mockRejectedValue(errorDb('23505'));
    await expect(service.update(id, { nombre: 'ADMINISTRADOR' })).rejects.toThrow(ConflictException);
  });
  it('R15: propaga errores inesperados de persistencia', async () => {
    repo.create.mockReturnValue(ejemplo());
    repo.save.mockRejectedValue(new Error('Fallo de prueba'));
    await expect(service.create({ nombre: 'LECTOR' })).rejects.toThrow('Fallo de prueba');
  });
});
'@


# Todas las verificaciones previas se completaron: escribir cambios.
try {
    foreach ($ruta in $archivos.Keys) {
        $destino = Join-Path $rol $ruta
        New-Item -ItemType Directory -Path (Split-Path -Parent $destino) -Force | Out-Null
        Guardar $destino $archivos[$ruta]
    }
    Guardar $app $appNuevo
    Write-Host '3/5 Ampliando unitarias y CI sin eliminar integracion-postgresql...'
    Push-Location $backend
    try { Ejecutar-Npm @('pkg','set',"scripts.test:unit:rol=$unitRol") } finally { Pop-Location }
    Guardar $ci $ciNuevo
} catch {
    # Restaurar solo los archivos que este script pretendia modificar.
    [IO.File]::WriteAllText($app,$appOriginal,$utf8)
    [IO.File]::WriteAllText($package,$pkgOriginal,$utf8)
    [IO.File]::WriteAllText($ci,$ciOriginal,$utf8)
    if (Test-Path -LiteralPath $rol) { Remove-Item -LiteralPath $rol -Recurse -Force }
    throw
}
if (-not $SoloGenerar) {
    Write-Host '4/5 ESLint, pruebas unitarias y cobertura (sin PostgreSQL)...'
    Push-Location $backend
    try {
        if (-not (Test-Path 'node_modules')) { Ejecutar-Npm @('ci') }
        Ejecutar-Npm @('run','lint')
        Ejecutar-Npm @('test','--','--runInBand','--runTestsByPath','src/persona/persona.service.spec.ts','src/rol/rol.service.spec.ts','--coverage','--collectCoverageFrom=src/persona/persona.service.ts','--collectCoverageFrom=src/rol/rol.service.ts')
        Write-Host '5/5 Compilando NestJS...'
        Ejecutar-Npm @('run','build')
    } finally { Pop-Location }
} else { Write-Host 'Validaciones omitidas por -SoloGenerar; ejecutelas antes de publicar.' }
Write-Host 'Revise git status y git diff. No se realizo commit ni push.'
& git -C $Raiz status --short
